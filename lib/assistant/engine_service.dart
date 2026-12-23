part of 'engine.dart';

/// Answers that need the built-in parser's result or an AI service: asking
/// the service, saying what failed, and reading the chat marks.
extension _ServiceAnswers on AssistantEngine {
  Future<void> _answerWithService(
    String text,
    int gen,
    LocalAgentResult parsed,
    String currency, {
    String? ownerRowId,
  }) async {
    if (gen != _generation) return;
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
    if (gen != _generation) return;
    final steps = await _stepsFor(outcome, parsed, currency, text);
    if (steps == null) return;
    await _applySteps(steps, gen, ownerRowId: ownerRowId);
  }

  /// Steps for a service's answer, or null when the user cancelled.
  Future<List<Step>?> _stepsFor(
    RemoteOutcome<AiUnderstanding> outcome,
    LocalAgentResult parsed,
    String currency,
    String text,
  ) async {
    switch (outcome) {
      case RemoteAnswered(:final value):
        return _stepsFromAnswer(
          value,
          currency: currency,
          parsed: parsed,
          text: text,
        );
      case RemoteCancelled():
        return null;
      case RemoteRefused():
        return [
          await _failedAnswer('The AI service would not answer that.', parsed),
        ];
      case RemoteUnavailable(:final reason, :final message, :final keyRefused):
        if (reason == RemoteUnavailableReason.noKey) {
          if (_unknownFood(parsed) || _asks(parsed)) {
            return [await _offline(parsed)];
          }
          return [
            const SayStep(
              "I didn't understand that. $suggestionText Add an AI key "
              'in Settings to ask in your own words.',
              action: TextAction.openKeys,
            ),
          ];
        }
        if (keyRefused) {
          // Never offer the camera here: a photo needs the same key.
          final rest = _unknownFood(parsed)
              ? "I don't know the calories for that food yet."
              : _hint(parsed);
          return [SayStep('$message $rest', action: TextAction.openKeys)];
        }
        return [await _failedAnswer(message, parsed)];
    }
  }

  /// The steps for one service answer: its words, then what it asked for.
  ///
  /// A question never changes saved data: when the user only asked, only the
  /// results that read are planned, and the answer text still shows. Actions
  /// the built-in parser found are not read here and are never touched.
  Future<List<Step>> _stepsFromAnswer(
    AiUnderstanding value, {
    required String currency,
    required LocalAgentResult parsed,
    required String text,
  }) async {
    final steps = <Step>[];
    final answer = readableDates(value.text.trim(), ctx.today());
    if (isOnlyQuestion(text)) {
      // The answer comes first; the reading steps follow it.
      if (answer.isNotEmpty) steps.add(SayStep(answer));
      final result = value.result;
      final readable = result == null ? null : _readOnly(result);
      if (readable != null) {
        steps.addAll(
          await _planner(currency).plan(readable, fromService: true),
        );
      }
      if (steps.isEmpty) steps.add(const SayStep(onlyLookedAnswer));
      return steps;
    }
    final unchanged = <String>[];
    if (answer.isNotEmpty) steps.add(SayStep(answer));
    final result = value.result;
    if (result != null && result is! NotUnderstood) {
      final sg = await _taskGroup(text, result);
      steps.addAll(
        await _planner(currency).plan(
          result,
          fromService: true,
          group: sg.group,
          unchanged: unchanged,
        ),
      );
    }
    // Words that say nothing and a change that says nothing still say this.
    if (steps.isEmpty) {
      if (unchanged.isNotEmpty) {
        steps.add(SayStep(alreadySetAnswer(unchanged.first)));
      } else {
        steps.add(await _offline(parsed));
      }
    }
    return steps;
  }

  /// [r] with only what reads kept: a listing or a question, and inside a
  /// Several just the children that only read. Null when nothing is left.
  LocalAgentResult? _readOnly(LocalAgentResult r) => switch (r) {
    ListFacts() || Question() => r,
    Several(:final results) => _readableSeveral(results),
    _ => null,
  };

  LocalAgentResult? _readableSeveral(List<LocalAgentResult> results) {
    final kept = <LocalAgentResult>[];
    for (final child in results) {
      final read = _readOnly(child);
      if (read != null) kept.add(read);
    }
    if (kept.isEmpty) return null;
    return Several(results: kept);
  }

  /// A service failed: say so once, then give the built-in answer.
  Future<SayStep> _failedAnswer(String message, LocalAgentResult parsed) async {
    if (_unknownFood(parsed)) {
      final SayStep offline = await _offline(parsed);
      return SayStep('$message ${offline.text}', action: TextAction.openCamera);
    }
    return SayStep('$message I used the built-in answers. ${_hint(parsed)}');
  }

  Future<SayStep> _offline(LocalAgentResult parsed) async {
    if (parsed is AddMeal && parsed.hasUnknownItems) {
      return SayStep(
        await _canReadPhotos()
            ? unknownFoodWithReader
            : unknownFoodWithoutReader,
        action: TextAction.openCamera,
      );
    }
    return SayStep(_hint(parsed));
  }

  /// True when the built-in parser has a question about this very message.
  bool _asks(LocalAgentResult parsed) => parsed is NotUnderstood && parsed.asks;

  /// That question, or else the general examples of what can be said.
  String _hint(LocalAgentResult parsed) =>
      parsed is NotUnderstood && parsed.asks
      ? parsed.suggestion
      : suggestionText;

  /// Whether the service and settings chosen now can read a photo.
  Future<bool> _canReadPhotos() async {
    try {
      return (await remote.order(null, true)).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  bool _unknownFood(LocalAgentResult r) => switch (r) {
    AddMeal() => r.hasUnknownItems,
    Several(:final results) => results.any(_unknownFood),
    _ => false,
  };

  Planner _planner(String currency) => Planner(
    db: db,
    ctx: ctx,
    tasks: tasks,
    money: money,
    memory: memory,
    calendar: calendar,
    answers: _answers,
    currency: currency,
    hasPhotoReader: _canReadPhotos,
  );

  Future<LocalAgentContext> _localContext() async {
    final cats = await money.categories();
    final habitRows = await db.select(db.habits).get();
    final currency = await settings.getString(SettingKeys.currency) ?? 'Rs';
    final reminder = await settings.getInt(
      SettingKeys.defaultReminderMinutes,
      fallback: 540,
    );
    final lead = await settings.getInt(
      SettingKeys.reminderLeadMinutes,
      fallback: 10,
    );
    return LocalAgentContext(
      defaultReminderTime: LocalTime(reminder ~/ 60 % 24, reminder % 60),
      defaultLeadMinutes: lead,
      currency: currency,
      customCategories: [
        for (final c in cats)
          if (c.kind == 'expense' && !c.builtin) c.name,
      ],
      habitNames: [for (final h in habitRows) h.name],
    );
  }

  /// Which words of the user were understood, as chat marks.
  List<TextMark> _marksFor(LocalAgentResult r, String text) {
    final s = r.spans;
    final found = <TextMark>[];
    void add(AgentSpan? span, MarkKind kind) {
      if (span == null || span.end <= span.start || span.end > text.length) {
        return;
      }
      found.add(TextMark(span.start, span.end, kind));
    }

    add(s.title, MarkKind.title);
    add(s.time, MarkKind.time);
    add(s.amount, MarkKind.amount);
    found.sort((a, b) => a.start.compareTo(b.start));
    final out = <TextMark>[];
    var last = 0;
    for (final m in found) {
      if (m.start < last) continue;
      out.add(m);
      last = m.end;
    }
    return out;
  }

  /// Reads the group out of [text], and the task without the group's words.
  ///
  /// "Finish the essay" means mark it done, unless there is no such task and
  /// the user named a group for it or was just asked for a title.
  Future<(LocalAgentResult, TaskGroup?)> _withGroup(
    String text,
    LocalAgentResult parsed,
    LocalAgentContext localCtx, {
    required bool answersTitle,
  }) async {
    final adds = isTaskAddResult(parsed);
    if (!adds && parsed is! CompleteTask) return (parsed, null);
    final match = extractGroup(text, await groups.groups());
    if (adds) {
      if (match.group == null) return (parsed, null);
      final without = LocalAgent.parse(match.text, ctx.now(), localCtx);
      return isTaskAddResult(without) ? (without, match.group) : (parsed, null);
    }
    if (match.group == null && !answersTitle) return (parsed, null);
    final done = LocalAgent.parse(match.text, ctx.now(), localCtx);
    final words = done is CompleteTask ? done.words : match.text;
    final open = await openTasks(db, tasks, ctx.today());
    if (matchTask(words, open) is! NoTaskMatch) return (done, null);
    final added = LocalAgent.parse('add ${match.text}', ctx.now(), localCtx);
    return added is AddTask ? (added, match.group) : (parsed, null);
  }

  Future<GroupMatch> _taskGroup(String text, LocalAgentResult parsed) async {
    if (!isTaskAddResult(parsed)) return GroupMatch(text, null);
    return extractGroup(text, await groups.groups());
  }

  Future<TaskGroup?> _liveGroup(String? id) async {
    if (id == null) return null;
    for (final g in await groups.groups()) {
      if (g.id == id) return g;
    }
    return null;
  }
}
