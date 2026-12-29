part of 'engine.dart';

/// Answers that need the built-in parser's result or an AI service: reading a
/// service's answer, saying what failed, and reading the chat marks.
///
/// Which of the two answers a message gets is decided in one place only, by
/// [_ServiceFirst._firstAnswer]; this file only turns an outcome into steps.
extension _ServiceAnswers on AssistantEngine {
  /// Steps for a service's answer, or null when there is nothing to show.
  Future<List<Step>?> _stepsFor(
    RemoteOutcome<AiUnderstanding> outcome,
    LocalAgentResult parsed,
    String currency,
    String text, {
    DateTime? sentAt,
  }) async {
    switch (outcome) {
      case RemoteAnswered(:final value):
        return _stepsFromAnswer(
          value,
          currency: currency,
          parsed: parsed,
          text: text,
          sentAt: sentAt,
        );
      case RemoteCancelled():
        return null;
      case RemoteRefused():
        if (parsed case NotUnderstood(asks: true)) {
          return [SayStep(parsed.suggestion)];
        }
        return [
          await _failedAnswer('The AI service would not answer that.', parsed),
        ];
      case RemoteUnavailable(:final reason, :final message, :final keyRefused):
        // A question about this very message is the whole answer, with no
        // word about the service in front of it.
        if (parsed case NotUnderstood(asks: true)) {
          return [SayStep(parsed.suggestion)];
        }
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
    DateTime? sentAt,
  }) async {
    final steps = <Step>[];
    final answer = readableClock(readableDates(value.text.trim(), ctx.today()));
    if (isOnlyQuestion(text)) {
      // The answer comes first; the reading steps follow it.
      final result = value.result;
      final readable = result == null ? null : _readOnly(result);
      final reading = readable == null
          ? const <Step>[]
          : await _planner(
              currency,
              sentAt: sentAt,
            ).plan(readable, fromService: true);
      final bool hasList =
          reading.any((Step s) => s is ListStep) || _hasListResult(result);
      if (answer.isNotEmpty && (!hasList || _adviceQuestion(parsed))) {
        steps.add(SayStep(answer, suggestions: value.suggestions));
      }
      steps.addAll(reading);
      if (steps.isEmpty) steps.add(const SayStep(onlyLookedAnswer));
      return steps;
    }
    final plan = <Step>[];
    final unchanged = <String>[];
    final LocalAgentResult? given = value.result;
    final result = _withDefaultLead(
      given == null ? null : repairFood(given, text),
      await settings.getInt(SettingKeys.reminderLeadMinutes, fallback: 10),
    );
    if (result != null && result is! NotUnderstood) {
      final sg = await _taskGroup(text, result);
      plan.addAll(
        await _planner(currency, sentAt: sentAt).plan(
          result,
          fromService: true,
          group: sg.group,
          unchanged: unchanged,
        ),
      );
    }
    final changesData = plan.any(
      (Step step) => step is ActStep || step is UndoLastStep,
    );
    final bool hasList =
        plan.any((Step step) => step is ListStep) ||
        _hasListResult(value.result);
    // Words next to a change can claim more than the change did, so only a
    // service that also asked something keeps them beside a write. A list
    // speaks for itself, unless the user also asked for advice.
    // Aurora asks for what is missing in its own words, so the service's
    // words would ask the same thing twice, or call it done too early.
    final bool asksItself = plan.any(_asksForMore);
    final showWords =
        answer.isNotEmpty &&
        !asksItself &&
        (!changesData || value.hasQuestion) &&
        (!hasList || _adviceQuestion(parsed));
    if (showWords) steps.add(SayStep(answer, suggestions: value.suggestions));
    steps.addAll(plan);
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

  /// True for the steps that ask the user for something that is missing.
  bool _asksForMore(Step step) => switch (step) {
    AskTitleStep() ||
    AskTimerLengthStep() ||
    AskTimerPickStep() ||
    AskWishPriceStep() ||
    AskWishDurationStep() ||
    AskWishPickStep() => true,
    _ => false,
  };

  /// A service gives 0 when no "minutes before" was said. The parser uses the
  /// user's own setting then, so a service's task does too.
  LocalAgentResult? _withDefaultLead(LocalAgentResult? r, int lead) =>
      switch (r) {
        AddTask(leadMinutes: 0) => AddTask(
          title: r.title,
          day: r.day,
          time: r.time,
          leadMinutes: lead,
          repeat: r.repeat,
          group: r.group,
          spans: r.spans,
        ),
        Several(:final results) => Several(
          results: [for (final c in results) _withDefaultLead(c, lead)!],
        ),
        _ => r,
      };

  /// [r] with only what reads kept: a listing or a question, and inside a
  /// Several just the children that only read. Null when nothing is left.
  LocalAgentResult? _readOnly(LocalAgentResult r) => switch (r) {
    ListFacts() ||
    Question() ||
    TimerQuestion() ||
    ListItems() ||
    WishQuestion() => r,
    Several(:final results) => _readableSeveral(results),
    _ => null,
  };

  bool _adviceQuestion(LocalAgentResult r) => switch (r) {
    Question(advice: true) => true,
    Several(:final results) => results.any(_adviceQuestion),
    _ => false,
  };

  bool _hasListResult(LocalAgentResult? r) => switch (r) {
    ListItems() => true,
    Several(:final results) => results.any(_hasListResult),
    _ => false,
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
    // A question about this very message needs no list of examples.
    if (_asks(parsed)) return SayStep('$message ${_hint(parsed)}');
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

  /// "mark it done" with no name of its own: the newest recent message that
  /// names one open task or habit is the thing meant. Any other case asks.
  Future<LocalAgentResult> _resolveReference(LocalAgentResult r) async {
    if (r is! CompleteTask || !r.refersBack) return r;
    final found = await findLastMentioned(db: db, ctx: ctx, tasks: tasks);
    return switch (found) {
      LastMentionedTask(:final open) => CompleteTask(
        words: open.task.title,
        spans: r.spans,
      ),
      // The planner turns a named habit into a logged habit with amount 1.
      LastMentionedHabit(:final habit) => CompleteTask(
        words: habit.name,
        spans: r.spans,
      ),
      _ => NotUnderstood(suggestion: whichOneAnswer, asks: true),
    };
  }

  Planner _planner(String currency, {DateTime? sentAt}) => Planner(
    db: db,
    ctx: ctx,
    tasks: tasks,
    habits: habits,
    food: food,
    money: money,
    wishes: wishes,
    memory: memory,
    calendar: calendar,
    answers: _answers,
    currency: currency,
    groups: groups,
    hasPhotoReader: _canReadPhotos,
    sentAt: sentAt,
  );

  Future<LocalAgentContext> _localContext() async {
    final cats = await money.categories();
    final habitRows = await db.select(db.habits).get();
    final currency = await _currency();
    final reminder = await settings.getInt(
      SettingKeys.defaultReminderMinutes,
      fallback: 540,
    );
    final lead = await settings.getInt(
      SettingKeys.reminderLeadMinutes,
      fallback: 10,
    );
    final groupRows = await groups.groups();
    final now = ctx.now().toUtc();
    final timers = await TimerRepository(db, ctx).all();
    final wishRows = await wishes.wishes();
    return LocalAgentContext(
      defaultReminderTime: LocalTime(reminder ~/ 60 % 24, reminder % 60),
      defaultLeadMinutes: lead,
      currency: currency,
      customCategories: [
        for (final c in cats)
          if (c.kind == 'expense' && !c.builtin) c.name,
      ],
      habitNames: [for (final h in habitRows) h.name],
      groupNames: [for (final g in groupRows) g.name],
      timerNames: [
        for (final t in timers)
          if (t.isActiveAt(now)) t.name,
      ],
      wishNames: [
        for (final w in wishRows)
          if (w.doneDay == null) w.name,
      ],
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
      if (kind == MarkKind.title && _coversWholeMessage(span, text)) return;
      found.add(TextMark(span.start, span.end, kind));
    }

    add(s.title, MarkKind.title);
    add(s.time, MarkKind.time);
    // Counts such as "8 glasses" stay peach. Only money gets its own colour.
    add(s.amount, r is MoneyResult ? MarkKind.money : MarkKind.amount);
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

  bool _coversWholeMessage(AgentSpan span, String text) {
    final String before = text.substring(0, span.start);
    final String after = text.substring(span.end);
    return before.trim().isEmpty &&
        after.replaceAll(RegExp(r'[\s.!?,;:]+'), '').isEmpty;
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
    // "add wash car to Study group": a grouping verb naming no open task is a
    // new task in that group, as it was before groups could be moved into.
    final grouped = await _groupOnlyAdd(text, parsed, localCtx);
    if (grouped != null) return grouped;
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

  /// The old add path for "add X to the Study group" when no open task is
  /// named, or null when the request is a real move.
  Future<(LocalAgentResult, TaskGroup?)?> _groupOnlyAdd(
    String text,
    LocalAgentResult parsed,
    LocalAgentContext localCtx,
  ) async {
    if (parsed is! ChangeTask || parsed.group == null) return null;
    if (parsed.day != null ||
        parsed.time != null ||
        parsed.title != null ||
        parsed.leadMinutes != null ||
        parsed.shiftMinutes != null) {
      return null;
    }
    final first = text
        .trim()
        .replaceFirst(
          RegExp(
            r'^(?:(?:please|hey|hi|hello|ok(?:ay)?|aurora|so|um)[,\s!]+)+',
            caseSensitive: false,
          ),
          '',
        )
        .split(RegExp(r'\s+'))
        .first
        .toLowerCase();
    if (first != 'add' && first != 'put') return null;
    final open = await openTasks(db, tasks, ctx.today());
    if (matchTask(parsed.words, open) is! NoTaskMatch) return null;
    // The old add path: read the words again without the group reading, so
    // the day, time and repeat come from the same parser as any other add.
    final add = LocalAgent.parse(
      'add ${parsed.words}',
      ctx.now(),
      LocalAgentContext(
        defaultReminderTime: localCtx.defaultReminderTime,
        defaultLeadMinutes: localCtx.defaultLeadMinutes,
        currency: localCtx.currency,
        customCategories: localCtx.customCategories,
        habitNames: localCtx.habitNames,
        groupNames: localCtx.groupNames,
        foodEntries: localCtx.foodEntries,
        skipGroups: true,
      ),
    );
    if (add is! AddTask) return null;
    // The category may not exist yet, so its name travels on the task and the
    // planner makes it in the same undoable step.
    return (
      AddTask(
        title: add.title,
        day: add.day,
        time: add.time,
        leadMinutes: add.leadMinutes,
        repeat: add.repeat,
        group: parsed.group,
        spans: add.spans,
      ),
      null,
    );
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
