part of 'engine.dart';

/// Applies the steps of a send inside the write lane: chat answers, cards
/// that ask first, direct writes with their Undo data, and Undo itself.
extension _StepRunner on AssistantEngine {
  Future<void> _applySteps(List<Step> steps, int gen, {String? ownerRowId}) =>
      _writes.run(() => _applyStepsInner(steps, gen, ownerRowId: ownerRowId));

  Future<void> _applyStepsInner(
    List<Step> steps,
    int gen, {
    String? ownerRowId,
    bool replacing = false,
  }) async {
    if (!replacing && gen != _generation) return;
    final askOn = await settings.getBool(SettingKeys.askBeforeAdding);
    for (final step in steps) {
      switch (step) {
        case SayStep(:final text, :final action, :final suggestions):
          final chips = suggestions.isNotEmpty
              ? suggestions
              : await _hints.forQuestion(text);
          await _store.addText(text, action, suggestions: chips);
        case AskCorrectionStep(:final original, :final title):
          _pendingCorrection = (
            original: original,
            title: title,
            at: ctx.now(),
          );
          await _store.addText(
            step.question,
            null,
            suggestions: <String>[title],
          );
        case ListStep(:final text, :final list):
          await _store.addText(text, null, list: list);
        case AskTitleStep():
          _pendingTitle = step;
          _pendingAt = ctx.now();
          _pendingOwnerRowId = ownerRowId;
          await _store.addText('What should I remind you about?', null);
        case AskTimerLengthStep():
          _clearPending();
          _pendingTimerName = step.name;
          _pendingTimerAt = ctx.now();
          await _store.addText(step.question, null);
        case AskTimerPickStep():
          _clearPending();
          _pendingTimerPick = (
            kind: step.kind,
            seconds: step.seconds,
            timers: step.timers,
          );
          _pendingTimerAt = ctx.now();
          await _store.addText(step.question, null);
        case AskWishPriceStep(:final name, :final months, :final monthlyMinor):
          _clearPending();
          final DateTime now = ctx.now();
          _pendingWish = (
            name: name,
            priceMinor: null,
            months: months,
            monthlyMinor: monthlyMinor,
            at: now,
          );
          await _store.addText(
            step.question,
            null,
            extra: <String, Object?>{
              'wishAsk': <String, Object?>{
                'name': name,
                'months': months,
                'monthly': monthlyMinor,
              },
            },
          );
        case AskWishDurationStep(:final name, :final priceMinor):
          _clearPending();
          final DateTime now = ctx.now();
          _pendingWish = (
            name: name,
            priceMinor: priceMinor,
            months: null,
            monthlyMinor: null,
            at: now,
          );
          await _store.addText(
            step.question,
            null,
            suggestions: const <String>['This month', '3 months', 'A year'],
            extra: <String, Object?>{
              'wishAsk': <String, Object?>{'name': name, 'price': priceMinor},
            },
          );
        case AskWishPickStep():
          _clearPending();
          _pendingWishPick = (
            amountMinor: step.amountMinor,
            back: step.back,
            questionOnly: step.questionOnly,
            wishes: step.wishes,
          );
          _pendingWishAt = ctx.now();
          await _store.addText(step.question, null);
        case UndoLastStep():
          await _undoNewest();
        case ActStep(:final action, :final fromService):
          await _doAction(
            action,
            fromService: fromService,
            askOn: askOn,
            replacing: replacing,
          );
      }
    }
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> _doAction(
    AssistantAction action, {
    required bool fromService,
    required bool askOn,
    bool replacing = false,
  }) async {
    final asks =
        !action.runsRightAway &&
        (action.alwaysAsks ||
            askOn ||
            (fromService && action.asksWhenFromService));
    if (asks) {
      await _store.addCard(await _askingCard(action));
      return;
    }
    final suggestions = await _hints.forCard(action);
    // The change and its card row are one write: both or neither.
    String? cardId;
    final result = await _runner.run(
      action,
      inSameWrite: (targetId) async {
        final card = (await _askingCard(action)).withState(
          CardState.added,
          target: targetId,
          suggestions: suggestions,
        );
        cardId = await _store.addCard(card);
      },
    );
    switch (result) {
      case RunDone(:final handle, :final targetId):
        if (cardId != null && handle.changeIds.isNotEmpty) {
          _handles[cardId!] = handle;
        }
        await _noticeSpending(action);
        await _noticeLimit(action);
        await _noticeWish(action, targetId);
      case RunFailed(:final reason, :final verbatim):
        // The old answer must not go when the new one could not be saved.
        if (replacing) throw const _ReplaceAborted();
        await _store.addText(
          verbatim ? reason : _failure(action, reason),
          null,
        );
    }
  }

  Future<CardPayload> _askingCard(AssistantAction action) async =>
      CardPayload.asking(
        action,
        today: ctx.today(),
        currency: await _currency(),
      );

  Future<String> _currency() async =>
      await settings.getString(SettingKeys.currency) ?? 'Rs';

  String _failure(AssistantAction action, String reason) {
    final title = describe(action, today: ctx.today(), currency: 'Rs').$1;
    return 'I couldn\'t save "$title": $reason.';
  }

  /// After a log, a limit habit says where it stands: the saved value after
  /// the write, never a number from the AI. Within the limit, or over it.
  Future<void> _noticeLimit(AssistantAction action) async {
    if (action is! LogHabitAction) return;
    final habit = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(action.habitId))).getSingleOrNull();
    if (habit == null) return;
    final entry = await habits.entryOn(habit.id, ctx.today());
    final reply = habitLimitReply(habit, entry?.value ?? 0);
    if (reply != null) await _store.addText(reply, null);
  }

  /// After a wish is added, say when its monthly amount does not fit the
  /// room the budget has left. After money moves, say where it stands.
  Future<void> _noticeWish(AssistantAction action, String? targetId) async {
    if (action is AddWishAction) {
      if (targetId == null) return;
      final WishPlan plan = await wishes.planForWish(targetId);
      if (plan.ready) return;
      final int room = await wishes.roomFor(wishId: targetId);
      if (plan.monthlyNeedMinor <= room) return;
      final String need = await money.cash(plan.monthlyNeedMinor);
      final String text = room > 0
          ? 'Your monthly budget has room for about '
                '${await money.cash(room)} a month, and this needs $need. '
                'Tap Edit to give it more time.'
          : 'Your monthly budget has no room left for this. '
                'Tap Edit to give it more time.';
      await _store.addText(text, null);
      return;
    }
    if (action is! WishMoneyAction) return;
    final WishPlan plan = await wishes.planForWish(action.wishId);
    final String amount = await money.cash(action.amountMinor);
    final StringBuffer out = StringBuffer();
    if (action.back) {
      if (action.clamped) {
        out.write(
          'You had only $amount saved for ${action.name}, so I took that '
          'back. ',
        );
      } else {
        out.write('$amount taken back from ${action.name}. ');
      }
    } else {
      out.write('$amount set aside for ${action.name}. ');
    }
    if (plan.ready) {
      out.write('You have all of it now! ');
    } else {
      out.write('${await money.cash(plan.leftMinor)} to go. ');
    }
    final MonthBudget budget = await money.monthBudget(monthKey(ctx.today()));
    if (budget.leftMinor < 0) {
      out.write(
        "That puts this month's budget "
        '${await money.cash(-budget.leftMinor)} over.',
      );
    } else {
      out.write(
        "This month's budget has "
        '${await money.cash(budget.leftMinor)} left.',
      );
    }
    await _store.addText(out.toString(), null);
  }

  /// After a third spending in one category within two weeks, the pattern is
  /// offered on a card. [MemoryRepository.propose] saves nothing by itself.
  Future<void> _noticeSpending(AssistantAction action) async {
    if (action is! AddSpendingAction || action.income) return;
    final categoryId = action.categoryId;
    if (categoryId == null) return;
    final today = ctx.today();
    final from = addDays(today, -13);
    final rows =
        await (db.select(db.transactions)..where(
              (t) =>
                  t.kind.equals('expense') &
                  t.categoryId.equals(categoryId) &
                  (t.day.isBiggerThanValue(from) | t.day.equals(from)) &
                  (t.day.isSmallerThanValue(today) | t.day.equals(today)),
            ))
            .get();
    if (rows.length < 3) return;
    final offer = await memory.propose(
      text: 'Often spends on ${action.categoryName}',
      topic: 'money',
    );
    if (offer is MemoryProposalReady) {
      await _store.addCard(
        await _askingCard(
          PatternAction(
            proposalId: offer.proposal.id,
            text: offer.proposal.content,
          ),
        ),
      );
    }
  }

  Future<UndoAnswer> _undoHandle(String key, UndoableAction handle) async {
    final result = await history.undoAction(handle);
    switch (result) {
      case UndoApplied():
        _handles.remove(key);
        final card = await _store.card(key);
        if (card != null) {
          await _store.updateCard(
            key,
            card.withState(CardState.undone, suggestions: const <String>[]),
          );
        }
        if (!_changes.isClosed) _changes.add(null);
        return UndoAnswer.done;
      case UndoConflict():
        return UndoAnswer.changedSince;
      default:
        _handles.remove(key);
        if (!_changes.isClosed) _changes.add(null);
        return UndoAnswer.gone;
    }
  }

  /// "Undo" as a chat command: takes back the newest card still held here.
  Future<void> _undoNewest() async {
    final rows = await chat.watchRecent().first;
    for (final row in rows.reversed) {
      if (row.who != 'card' || !_handles.containsKey(row.id)) continue;
      final card = await _store.card(row.id);
      final title = card?.title ?? '';
      final result = await _undoHandle(row.id, _handles[row.id]!);
      final said = switch (result) {
        UndoAnswer.done => 'Undone: $title.',
        UndoAnswer.changedSince =>
          '"$title" changed after that, so I left it as it is.',
        UndoAnswer.gone => 'There is nothing recent I can undo.',
      };
      await _store.addText(said, null);
      return;
    }
    await _store.addText('There is nothing recent I can undo.', null);
  }
}
