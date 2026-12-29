/// The assistant engine: reads what the user said, asks the built-in parser
/// first, asks an AI service only when it is needed and a key is saved, and
/// writes through the repositories with Undo for every change.
///
/// Two lanes keep things in order. Turns (one send at a time) wait for the
/// earlier turn. Writes (what changes data: Add it, Don't add, Undo, and the
/// steps of a send) run one at a time, so a second tap writes nothing new.
library;

import 'dart:async';
import 'dart:convert';

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/chat_store.dart';
import 'package:aurora/assistant/day_question.dart';
import 'package:aurora/assistant/food_estimates.dart';
import 'package:aurora/assistant/group_words.dart';
import 'package:aurora/assistant/habit_state.dart';
import 'package:aurora/assistant/hints.dart';
import 'package:aurora/assistant/last_mentioned.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/photos.dart';
import 'package:aurora/assistant/planner.dart';
import 'package:aurora/assistant/question_words.dart';
import 'package:aurora/assistant/request.dart';
import 'package:aurora/assistant/runner.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

part 'engine_first.dart';
part 'engine_service.dart';
part 'engine_steps.dart';
part 'engine_followup.dart';
part 'engine_replace.dart';

/// Runs its jobs one after another, whatever happened to the one before.
class _Lane {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then<void>((_) {}, onError: (Object e, StackTrace st) {});
    return result;
  }
}

class AssistantEngine implements Assistant {
  AssistantEngine({
    required this.db,
    required this.ctx,
    required this.remote,
    required this.settings,
    required this.chat,
    required this.tasks,
    required this.habits,
    required this.food,
    required this.money,
    required this.calendar,
    required this.memory,
    required this.history,
    required this.groups,
    this.serviceLimit = defaultServiceLimit,
  }) {
    _store = ChatStore(db, chat);
    _runner = ActionRunner(
      db: db,
      ctx: ctx,
      history: history,
      tasks: tasks,
      habits: habits,
      food: food,
      money: money,
      wishes: wishes,
      memory: memory,
      groups: groups,
    );
    _answers = Answers(
      db: db,
      ctx: ctx,
      tasks: tasks,
      food: food,
      money: money,
      calendar: calendar,
      settings: settings,
    );
    _requests = RequestBuilder(
      db: db,
      ctx: ctx,
      tasks: tasks,
      memory: memory,
      settings: settings,
      money: money,
    );
    _photos = PhotoFlow(
      remote: remote,
      settings: settings,
      ctx: ctx,
      runner: _runner,
      money: money,
      food: food,
    );
    _hints = HintSource(db: db, ctx: ctx, tasks: tasks);
  }

  final AuroraDatabase db;
  final AppClock ctx;
  final AiAgent remote;
  final SettingsRepository settings;
  final ChatRepository chat;
  final TaskRepository tasks;
  final HabitRepository habits;
  final FoodRepository food;
  final MoneyRepository money;
  final CalendarRepository calendar;
  final MemoryRepository memory;
  final HistoryRepository history;
  final GroupRepository groups;

  late final WishRepository wishes = WishRepository(db, ctx, settings);

  /// How long one message waits for the AI service. The 12-second default is
  /// for the phone; tests pass a shorter one.
  final Duration serviceLimit;

  late final ChatStore _store;
  late final ActionRunner _runner;
  late final Answers _answers;
  late final RequestBuilder _requests;
  late final PhotoFlow _photos;
  late final HintSource _hints;

  final _Lane _turns = _Lane();
  final _Lane _writes = _Lane();
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<bool> _thinkingChanges =
      StreamController<bool>.broadcast();
  final Set<int> _activeTurns = <int>{};
  bool _lastThinking = false;
  int _turnSeq = 0;

  /// Bumped by [cancel]. A turn answers only while the value it started with
  /// is still current.
  int _generation = 0;
  AiCancelToken? _remoteToken;

  /// Undo data, held only in memory, keyed by card row id or photo add id.
  final Map<String, UndoableAction> _handles = <String, UndoableAction>{};

  /// "Remind me tonight" waiting for its title.
  /// A message waiting for its day: the row, the words and when it was asked.
  ({String rowId, String text, DateTime at})? _pendingDay;

  AskTitleStep? _pendingTitle;
  DateTime? _pendingAt;
  String? _pendingOwnerRowId;

  /// "Set a timer" waiting for its length.
  String? _pendingTimerName;
  DateTime? _pendingTimerAt;

  /// "Which timer" waiting for the name of one.
  ({TimerChangeKind kind, int seconds, List<TimerPick> timers})?
  _pendingTimerPick;

  /// A wish question waiting for its price or its time.
  ({String name, int? priceMinor, int? months, int? monthlyMinor, DateTime at})?
  _pendingWish;

  /// "Which wish" waiting for a name.
  ({int amountMinor, bool back, bool questionOnly, List<WishPick> wishes})?
  _pendingWishPick;
  DateTime? _pendingWishAt;

  /// "Did you mean ...?": the original request, waiting for yes or the title.
  ({LocalAgentResult original, String title, DateTime at})? _pendingCorrection;

  /// The title question each user row answered, for when that row is corrected.
  final Map<String, AskTitleStep> _titleAnswers = <String, AskTitleStep>{};

  // ------------------------------------------------------------------
  // Streams
  // ------------------------------------------------------------------

  @override
  Stream<List<ChatEntry>> watchChat() => Stream.multi((out) {
    List<ChatMessage>? rows;
    void emit() {
      final current = rows;
      if (current != null) {
        out.add(entriesFrom(current, canUndo: _handles.containsKey));
      }
    }

    final rowsSub = chat.watchRecent().listen((r) {
      rows = r;
      emit();
    }, onError: out.addError);
    final changesSub = _changes.stream.listen((_) => emit());
    out.onCancel = () {
      rowsSub.cancel();
      changesSub.cancel();
    };
  });

  @override
  Stream<bool> watchThinking() => Stream.multi((out) {
    out.add(_activeTurns.isNotEmpty);
    final sub = _thinkingChanges.stream.listen(out.add);
    out.onCancel = () => sub.cancel();
  });

  @override
  Stream<List<String>> watchHints() => watchTables(db, [
    db.tasks,
    db.taskCompletions,
    db.meals,
    db.habits,
    db.habitEntries,
    db.transactions,
    db.bills,
    db.chatMessages,
  ], () => _hints.compute());

  // ------------------------------------------------------------------
  // Send and cancel
  // ------------------------------------------------------------------

  @override
  Future<SendOutcome> send(
    String text, {
    bool heard = false,
    String? replaces,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return SendOutcome.answered;
    final gen = _generation;
    final turn = ++_turnSeq;
    _activeTurns.add(turn);
    _emitThinking();
    try {
      if (replaces != null) {
        return await _turns.run(() => _runReplace(clean, replaces, gen));
      }
      await _turns.run(() => _runTurn(clean, gen, heard: heard));
      return SendOutcome.answered;
    } finally {
      _activeTurns.remove(turn);
      _emitThinking();
    }
  }

  @override
  Future<void> cancel() async {
    _generation++;
    _remoteToken?.cancel();
    _remoteToken = null;
    _activeTurns.clear();
    _emitThinking();
  }

  /// Stops the open request and closes the streams, when the app shuts this
  /// environment down.
  Future<void> dispose() async {
    await cancel();
    await _changes.close();
    await _thinkingChanges.close();
  }

  void _emitThinking() {
    if (_thinkingChanges.isClosed) return;
    final now = _activeTurns.isNotEmpty;
    if (now == _lastThinking) return;
    _lastThinking = now;
    _thinkingChanges.add(now);
  }

  Future<void> _runTurn(String said, int gen, {bool heard = false}) async {
    try {
      final DateTime sentAt = ctx.now();
      final correction = _takePendingCorrection();
      if (correction != null &&
          (_isYes(said) || _sameTitle(said, correction.title))) {
        final localCtx = await _localContext();
        final corrected = _correctedResult(
          correction.original,
          correction.title,
        );
        final rowId = await _writes.run(
          () => _store.addUser(said, const [], heard: heard),
        );
        await _applySteps(
          await _planner(localCtx.currency).plan(corrected),
          gen,
          ownerRowId: rowId,
        );
        return;
      }
      final followUp = await _cardFollowUp(said);
      if (followUp != null) {
        final rowId = await _writes.run(
          () => _store.addUser(said, const [], heard: heard),
        );
        await _applySteps(followUp, gen, ownerRowId: rowId);
        return;
      }
      final ({String name, DateTime at})? pendingTimer = _takePendingTimer();
      final ({TimerChangeKind kind, int seconds, List<TimerPick> timers})?
      pendingPick = _takePendingTimerPick();

      if (pendingTimer != null) {
        if (_isCancel(said)) {
          await _writes.run(() => _store.addUser(said, const [], heard: heard));
          await _writes.run(() => _store.addText(cancelledAnswer, null));
          return;
        }
        final Duration? length = parseTimerLength(said);
        if (length != null && length.inSeconds >= 1) {
          final rowId = await _writes.run(
            () => _store.addUser(said, const [], heard: heard),
          );
          await _applySteps(
            [
              ActStep(
                StartTimerAction(
                  seconds: length.inSeconds,
                  name: pendingTimer.name,
                  fromUtc: sentAt,
                ),
              ),
            ],
            gen,
            ownerRowId: rowId,
          );
          return;
        }
      }
      if (pendingPick != null) {
        final TimerPick? picked = _matchTimerPick(said, pendingPick.timers);
        if (picked != null) {
          final rowId = await _writes.run(
            () => _store.addUser(said, const [], heard: heard),
          );
          await _applySteps(
            [
              ActStep(
                ChangeTimerAction(
                  timerId: picked.id,
                  kind: _timerKindWord(pendingPick.kind),
                  name: picked.name,
                  seconds: pendingPick.seconds,
                ),
              ),
            ],
            gen,
            ownerRowId: rowId,
          );
          return;
        }
      }

      final ({
        int amountMinor,
        bool back,
        bool questionOnly,
        List<WishPick> wishes,
      })?
      pendingWishPick = _takePendingWishPick();
      if (pendingWishPick != null) {
        final WishPick? picked = _matchWishPick(said, pendingWishPick.wishes);
        if (picked != null) {
          final rowId = await _writes.run(
            () => _store.addUser(said, const [], heard: heard),
          );
          final localCtx = await _localContext();
          if (pendingWishPick.questionOnly) {
            await _applySteps(
              await _planner(localCtx.currency).wishQuestionById(picked.id),
              gen,
              ownerRowId: rowId,
            );
          } else {
            int amount = pendingWishPick.amountMinor;
            var clamped = false;
            if (pendingWishPick.back) {
              final WishPlan plan = await wishes.planForWish(picked.id);
              if (plan.savedMinor <= 0) {
                await _applySteps(
                  <Step>[SayStep('Nothing is saved for ${picked.name} yet.')],
                  gen,
                  ownerRowId: rowId,
                );
                return;
              }
              if (amount > plan.savedMinor) {
                amount = plan.savedMinor;
                clamped = true;
              }
            }
            await _applySteps(
              [
                ActStep(
                  WishMoneyAction(
                    wishId: picked.id,
                    name: picked.name,
                    amountMinor: amount,
                    back: pendingWishPick.back,
                    clamped: clamped,
                  ),
                ),
              ],
              gen,
              ownerRowId: rowId,
            );
          }
          return;
        }
      }

      final ({
        String name,
        int? priceMinor,
        int? months,
        int? monthlyMinor,
        DateTime at,
      })?
      pendingWish = await _takePendingWish();
      if (pendingWish != null) {
        final ({int? amountMinor, bool monthly, int? months})? answer =
            parseWishAnswer(said);
        int? priceMinor = pendingWish.priceMinor;
        int? months = pendingWish.months;
        int? monthlyMinor = pendingWish.monthlyMinor;
        bool taken = false;
        if (answer != null) {
          if (priceMinor == null) {
            if (answer.amountMinor != null && !answer.monthly) {
              priceMinor = answer.amountMinor;
              if (answer.months != null) {
                months = answer.months;
                monthlyMinor = null;
              }
              taken = true;
            } else if (answer.months != null) {
              // The time came first: keep it and ask only for the price.
              months = answer.months;
              monthlyMinor = null;
              taken = true;
            }
          } else if (answer.months != null) {
            // Said together with a price, that price is the newer one.
            priceMinor = answer.amountMinor ?? priceMinor;
            months = answer.months;
            monthlyMinor = null;
            taken = true;
          } else if (answer.amountMinor != null) {
            monthlyMinor = answer.amountMinor;
            months = null;
            taken = true;
          }
        }
        if (taken) {
          final rowId = await _writes.run(
            () => _store.addUser(said, const [], heard: heard),
          );
          final localCtx = await _localContext();
          await _applySteps(
            await _planner(localCtx.currency).plan(
              AddWish(
                name: pendingWish.name,
                priceMinor: priceMinor,
                months: months,
                monthlyMinor: monthlyMinor,
              ),
            ),
            gen,
            ownerRowId: rowId,
          );
          return;
        }
        // Anything else drops the question and is read normally.
      }

      final localCtx = await _localContext();
      // [said] is what the chat keeps; [text] is what is read. They differ
      // only when the day had two meanings.
      final waiting = _takePendingDay();
      final answered = waiting == null
          ? null
          : answerDay(waiting.text, said, today: ctx.today());
      final check = answered == null
          ? checkDay(said, today: ctx.today(), hour: ctx.now().hour)
          : null;
      final text = answered ?? check!.text;
      final originalParsed = LocalAgent.parse(text, ctx.now(), localCtx);
      final pending = _takePending();
      final (parsedBefore, group) = await _withGroup(
        text,
        originalParsed,
        localCtx,
        answersTitle: pending != null,
      );
      final parsed = await _resolveReference(parsedBefore);

      // A secret is never stored, sent or kept as a title.
      if (_containsSecret(originalParsed)) {
        final rowId = await _writes.run(
          () => _store.addUser(privateNote, null),
        );
        await _applySteps(
          await _planner(localCtx.currency).plan(parsed),
          gen,
          ownerRowId: rowId,
        );
        return;
      }

      final marks = _marksFor(
        text == said
            ? originalParsed
            : LocalAgent.parse(said, ctx.now(), localCtx),
        said,
      );
      final rowId = await _writes.run(
        () => _store.addUser(said, marks, heard: heard),
      );

      final question = check?.question;
      if (question != null &&
          pending == null &&
          !_settledByParser(originalParsed) &&
          !isOnlyQuestion(text)) {
        _pendingDay = (rowId: rowId, text: said, at: ctx.now());
        await _writes.run(() => _store.addText(question, null));
        return;
      }

      if (pending != null) {
        _titleAnswers[rowId] = pending;
        if (_isCancel(text)) {
          await _writes.run(() => _store.addText(cancelledAnswer, null));
          return;
        }
        if (_isPlainTitle(parsed, ctx.today())) {
          final live = await _liveGroup(pending.groupId);
          await _applySteps(
            [
              ActStep(
                AddTaskAction(
                  title: _titleFrom(parsed, text),
                  day: pending.day,
                  timeMinutes: pending.timeMinutes,
                  leadMinutes: localCtx.defaultLeadMinutes,
                  groupId: live?.id,
                  groupName: live?.name,
                ),
              ),
            ],
            gen,
            ownerRowId: rowId,
          );
          return;
        }
      }

      // Every other message: the service first when a key is saved, with the
      // parser as a silent backup that never loses a reminder.
      final answer = await _firstAnswer(
        text: text,
        gen: gen,
        parsed: parsed,
        steps: () async => _planner(
          localCtx.currency,
          sentAt: sentAt,
        ).plan(parsed, group: group),
        // The first message and the question are inside [text] now.
        replaces: answered == null ? null : waiting!.rowId,
        sentAt: sentAt,
      );
      final steps = answer.steps;
      if (steps == null) return;
      await _applySteps(steps, gen, ownerRowId: rowId);
    } catch (_) {
      if (gen == _generation) {
        await _writes.run(
          () => _store.addText(
            'I stopped before finishing that. Check the cards above.',
            null,
          ),
        );
      }
    }
  }

  // ------------------------------------------------------------------
  // Card buttons
  // ------------------------------------------------------------------

  @override
  Future<void> confirm(String cardId) => _writes.run(() async {
    final card = await _store.card(cardId);
    if (card == null || card.state != CardState.asking) return;
    final action = card.action;
    final suggestions = await _hints.forCard(action);
    final result = await _runner.run(
      action,
      inSameWrite: (targetId) => _store.updateCard(
        cardId,
        card.withState(
          CardState.added,
          target: targetId,
          suggestions: suggestions,
        ),
      ),
    );
    switch (result) {
      case RunDone(:final handle, :final targetId):
        if (handle.changeIds.isNotEmpty) _handles[cardId] = handle;
        if (!_changes.isClosed) _changes.add(null);
        await _noticeSpending(action);
        await _noticeLimit(action);
        await _noticeWish(action, targetId);
      case RunFailed(:final reason):
        await _store.addText(_failure(action, reason), null);
    }
  });

  @override
  Future<void> reject(String cardId) => _writes.run(() async {
    final card = await _store.card(cardId);
    if (card == null || card.state != CardState.asking) return;
    final action = card.action;
    if (action is PatternAction) {
      await memory.decline(action.proposalId);
    }
    await _store.updateCard(cardId, card.withState(CardState.declined));
    if (!_changes.isClosed) _changes.add(null);
  });

  @override
  Future<UndoAnswer> undo(String cardId) => _writes.run(() async {
    final handle = _handles[cardId];
    if (handle == null) return UndoAnswer.gone;
    return _undoHandle(cardId, handle);
  });

  @override
  Future<UndoAnswer> undoAdded(AddedHandle handle) => _writes.run(() async {
    final held = _handles[handle.id];
    if (held == null) return UndoAnswer.gone;
    return _undoHandle(handle.id, held);
  });

  @override
  Future<void> clearChat() => _writes.run(() async {
    _handles.clear();
    _pendingTitle = null;
    _pendingDay = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
    _pendingCorrection = null;
    _pendingWish = null;
    _pendingWishPick = null;
    _pendingWishAt = null;
    _titleAnswers.clear();
    await _store.clear();
    if (!_changes.isClosed) _changes.add(null);
  });

  @override
  Future<DeletedMessages> deleteMessages(Set<String>? ids) =>
      _writes.run(() async {
        final deleted = await _store.deleteMessages(ids);
        // A question that was deleted no longer waits for its answer.
        if (deleted.newest) _clearPending();
        return deleted;
      });

  @override
  Future<void> restoreMessages(DeletedMessages deleted) =>
      _writes.run(() async {
        if (deleted is DeletedRows) await _store.restoreMessages(deleted);
      });

  // ------------------------------------------------------------------
  // Photos
  // ------------------------------------------------------------------

  @override
  Future<PhotoReadiness> photoReadiness() => _photos.readiness();

  @override
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject) =>
      _photos.read(bytes, subject);

  @override
  void cancelPhoto() => _photos.cancel();

  @override
  Future<AddedHandle> addMeal(FoodFound found, MealSlot slot) =>
      _writes.run(() async => _addedFrom(await _photos.addMeal(found, slot)));

  @override
  Future<AddedHandle> addReceipt(ReceiptFound receipt) =>
      _writes.run(() async => _addedFrom(await _photos.addReceipt(receipt)));

  AddedHandle _addedFrom(RunResult result) {
    switch (result) {
      case RunDone(:final handle, :final targetId):
        final id = newId();
        if (handle.changeIds.isNotEmpty) _handles[id] = handle;
        if (!_changes.isClosed) _changes.add(null);
        return AddedHandle(id, targetId ?? '');
      case RunFailed(:final reason):
        throw StateError(reason);
    }
  }
}
