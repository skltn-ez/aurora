part of 'engine.dart';

sealed class _PlanOutcome {
  const _PlanOutcome();
}

final class _PlanReady extends _PlanOutcome {
  const _PlanReady(this.plan);
  final _TurnPlan plan;
}

final class _PlanStopped extends _PlanOutcome {
  const _PlanStopped();
}

final class _PlanFailed extends _PlanOutcome {
  const _PlanFailed();
}

final class _TurnPlan {
  const _TurnPlan({
    required this.steps,
    required this.userText,
    required this.marks,
    required this.heard,
  });

  final List<Step> steps;
  final String userText;
  final List<TextMark>? marks;
  final bool heard;
}

class _ReplaceAborted implements Exception {
  const _ReplaceAborted();
}

extension _Replacement on AssistantEngine {
  Future<SendOutcome> _runReplace(String text, String replaces, int gen) async {
    try {
      final oldRow = await _rowById(replaces);
      if (oldRow == null || oldRow.who != 'me') return SendOutcome.kept;
      if ((oldRow.body ?? '').trim() == text.trim()) return SendOutcome.kept;

      final rows = await _allRows();
      final turnIds = _turnRowIds(rows, replaces);
      if (turnIds == null) return SendOutcome.kept;
      if (!_canFixTurn(rows, turnIds, replaces)) return SendOutcome.kept;

      final planned = await _planForReplace(text, replaces, gen);
      if (planned is _PlanStopped) return SendOutcome.stopped;
      if (planned is _PlanFailed) return SendOutcome.kept;
      final plan = (planned as _PlanReady).plan;
      if (gen != _generation) return SendOutcome.stopped;

      final ok = await _writes.run(
        () => _commitReplacement(replaces, plan, gen),
      );
      return ok ? SendOutcome.answered : SendOutcome.kept;
    } catch (_) {
      return SendOutcome.kept;
    }
  }

  Future<ChatMessage?> _rowById(String id) => (db.select(
    db.chatMessages,
  )..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<List<ChatMessage>> _allRows() async {
    final all = await (db.select(
      db.chatMessages,
    )..orderBy([(m) => OrderingTerm.asc(m.seq)])).get();
    return all;
  }

  /// Row ids of the turn: the user row [replaces] and every row after it up to
  /// (but not including) the next user row.
  List<String>? _turnRowIds(List<ChatMessage> rows, String replaces) {
    final start = rows.indexWhere((r) => r.id == replaces);
    if (start < 0) return null;
    final ids = <String>[rows[start].id];
    for (var i = start + 1; i < rows.length; i++) {
      if (rows[i].who == 'me') break;
      ids.add(rows[i].id);
    }
    return ids;
  }

  bool _canFixTurn(
    List<ChatMessage> rows,
    List<String> turnIds,
    String replaces,
  ) {
    final turn = turnIds.toSet();
    ChatMessage? user;
    for (final r in rows) {
      if (r.id == replaces) {
        user = r;
        break;
      }
    }
    if (user == null || user.who != 'me') return false;
    final payload = _decodeMap(user.payload);
    if (payload?['heard'] != true) return false;
    for (final r in rows) {
      if (!turn.contains(r.id) || r.who != 'card') continue;
      final p = CardPayload.fromJson(_decodeMap(r.payload));
      if (p != null &&
          p.state == CardState.added &&
          !_handles.containsKey(r.id)) {
        return false;
      }
    }
    return true;
  }

  Map<String, Object?>? _decodeMap(String? text) {
    if (text == null) return null;
    try {
      final v = jsonDecode(text);
      return v is Map ? Map<String, Object?>.from(v) : null;
    } on FormatException {
      return null;
    }
  }

  Future<_PlanOutcome> _planForReplace(
    String text,
    String replaces,
    int gen,
  ) async {
    try {
      final localCtx = await _localContext();
      final originalParsed = LocalAgent.parse(text, ctx.now(), localCtx);
      // The title question this message once answered, never a newer one.
      final pending = _titleAnswers[replaces];
      final (parsed, group) = await _withGroup(
        text,
        originalParsed,
        localCtx,
        answersTitle: pending != null,
      );

      if (_containsSecret(originalParsed)) {
        final steps = await _planner(localCtx.currency).plan(originalParsed);
        if (gen != _generation) return const _PlanStopped();
        return _PlanReady(
          _TurnPlan(
            steps: steps,
            userText: privateNote,
            marks: null,
            heard: false,
          ),
        );
      }

      final marks = _marksFor(originalParsed, text);
      if (pending != null) {
        if (_isCancel(text)) {
          return _PlanReady(
            _TurnPlan(
              steps: const [SayStep(cancelledAnswer)],
              userText: text,
              marks: marks,
              heard: true,
            ),
          );
        }
        if (_isPlainTitle(parsed, ctx.today())) {
          final live = await _liveGroup(pending.groupId);
          return _PlanReady(
            _TurnPlan(
              steps: [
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
              userText: text,
              marks: marks,
              heard: true,
            ),
          );
        }
      }

      if (parsed is NotUnderstood || _unknownFood(parsed)) {
        final request = await _requests.build(text);
        final token = AiCancelToken();
        _remoteToken = token;
        late RemoteOutcome<AiUnderstanding> outcome;
        try {
          outcome = await remote.understand(request, cancel: token);
        } catch (_) {
          outcome = RemoteUnavailable<AiUnderstanding>(
            RemoteUnavailableReason.failed,
            'The AI service had a problem.',
          );
        } finally {
          if (identical(_remoteToken, token)) _remoteToken = null;
        }
        if (gen != _generation) return const _PlanStopped();
        switch (outcome) {
          case RemoteCancelled():
            return const _PlanStopped();
          case RemoteRefused():
          case RemoteUnavailable():
            return const _PlanFailed();
          case RemoteAnswered(:final value):
            final steps = <Step>[];
            final answer = value.text.trim();
            if (answer.isNotEmpty) steps.add(SayStep(answer));
            final result = value.result;
            if (result != null && result is! NotUnderstood) {
              final sg = await _taskGroup(text, result);
              steps.addAll(
                await _planner(localCtx.currency)
                    .plan(result, fromService: true, group: sg.group),
              );
            }
            if (steps.isEmpty) steps.add(await _offline(parsed));
            if (gen != _generation) return const _PlanStopped();
            return _PlanReady(
              _TurnPlan(
                steps: steps,
                userText: text,
                marks: marks,
                heard: true,
              ),
            );
        }
      }

      final steps = await _planner(localCtx.currency)
          .plan(parsed, group: group);
      if (gen != _generation) return const _PlanStopped();
      return _PlanReady(
        _TurnPlan(steps: steps, userText: text, marks: marks, heard: true),
      );
    } catch (_) {
      return const _PlanFailed();
    }
  }

  Future<bool> _commitReplacement(
    String replaces,
    _TurnPlan plan,
    int gen,
  ) async {
    if (gen != _generation) return false;
    final rows = await _allRows();
    // Read again: a card may have been confirmed while the answer was made.
    final turnIds = _turnRowIds(rows, replaces);
    if (turnIds == null || !_canFixTurn(rows, turnIds, replaces)) return false;
    final turnSet = turnIds.toSet();
    // Collect actions/handles for added cards in the turn.
    final undoHandles = <String, UndoableAction>{};
    final askingPatternIds = <String>[];
    for (final r in rows) {
      if (!turnSet.contains(r.id) || r.who != 'card') continue;
      final p = CardPayload.fromJson(_decodeMap(r.payload));
      if (p == null) continue;
      if (p.state == CardState.added) {
        final h = _handles[r.id];
        if (h == null) throw const _ReplaceAborted();
        undoHandles[r.id] = h;
      } else if (p.state == CardState.asking && p.action is PatternAction) {
        askingPatternIds.add((p.action as PatternAction).proposalId);
      }
    }

    final savedHandles = Map<String, UndoableAction>.from(_handles);
    final savedTitle = _pendingTitle;
    final savedAt = _pendingAt;
    final savedOwner = _pendingOwnerRowId;
    final answered = _titleAnswers[replaces];
    String? newRowId;
    try {
      await db.transaction(() async {
        // Undo added cards in reverse row order (newest first).
        final ordered = rows
            .where((r) => undoHandles.containsKey(r.id))
            .map((r) => r.id)
            .toList()
            .reversed;
        for (final cardId in ordered) {
          final handle = undoHandles[cardId]!;
          for (final changeId in handle.changeIds) {
            final r = await history.undo(changeId);
            if (r is! UndoApplied) throw const _ReplaceAborted();
          }
        }
        for (final proposalId in askingPatternIds) {
          await memory.decline(proposalId);
        }
        await _store.deleteRows(turnIds);
        if (_pendingOwnerRowId == replaces) _clearPending();
        final userRowId = await _store.addUser(
          plan.userText,
          plan.marks,
          heard: plan.heard,
        );
        newRowId = userRowId;
        await _applyStepsInner(
          plan.steps,
          gen,
          ownerRowId: userRowId,
          replacing: true,
        );
      });
      // Remove undone handles only after commit.
      for (final id in undoHandles.keys) {
        _handles.remove(id);
      }
      _titleAnswers.remove(replaces);
      if (answered != null && newRowId != null) {
        _titleAnswers[newRowId!] = answered;
      }
      if (!_changes.isClosed) _changes.add(null);
      return true;
    } catch (_) {
      // Restore handles map (transaction rolled back DB changes).
      _handles
        ..clear()
        ..addAll(savedHandles);
      _pendingTitle = savedTitle;
      _pendingAt = savedAt;
      _pendingOwnerRowId = savedOwner;
      return false;
    }
  }
}
