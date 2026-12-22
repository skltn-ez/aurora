part of 'engine.dart';

/// Answers that need the built-in parser's result or an AI service: asking
/// the service, saying what failed, and reading the chat marks.
extension _ServiceAnswers on AssistantEngine {
  Future<void> _answerWithService(
    String text,
    int gen,
    LocalAgentResult parsed,
    String currency,
  ) async {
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
    final steps = await _stepsFor(outcome, parsed, currency);
    if (steps == null) return;
    await _applySteps(steps, gen);
  }

  /// Steps for a service's answer, or null when the user cancelled.
  Future<List<Step>?> _stepsFor(
    RemoteOutcome<AiUnderstanding> outcome,
    LocalAgentResult parsed,
    String currency,
  ) async {
    switch (outcome) {
      case RemoteAnswered(:final value):
        final steps = <Step>[];
        final answer = value.text.trim();
        if (answer.isNotEmpty) steps.add(SayStep(answer));
        final result = value.result;
        if (result != null && result is! NotUnderstood) {
          steps.addAll(
            await _planner(currency).plan(result, fromService: true),
          );
        }
        if (steps.isEmpty) steps.add(_offline(parsed));
        return steps;
      case RemoteCancelled():
        return null;
      case RemoteRefused():
        return [_failedAnswer('The AI service would not answer that.', parsed)];
      case RemoteUnavailable(:final reason, :final message):
        if (reason == RemoteUnavailableReason.noKey) {
          return [
            _unknownFood(parsed)
                ? _offline(parsed)
                : const SayStep(
                    "I didn't understand that. $suggestionText Add an AI key "
                    'in Settings to ask in your own words.',
                    action: TextAction.openKeys,
                  ),
          ];
        }
        return [_failedAnswer(message, parsed)];
    }
  }

  /// A service failed: say so once, then give the built-in answer.
  SayStep _failedAnswer(String message, LocalAgentResult parsed) {
    if (_unknownFood(parsed)) {
      return SayStep(
        '$message ${_offline(parsed).text}',
        action: TextAction.openCamera,
      );
    }
    return SayStep('$message I used the built-in answers. $suggestionText');
  }

  SayStep _offline(LocalAgentResult parsed) {
    if (parsed is AddMeal && parsed.hasUnknownItems) {
      final names = [
        for (final i in parsed.items)
          if (!i.isKnown) i.name,
      ];
      return SayStep(
        "I don't know the calories for ${names.join(', ')}. "
        'Take a photo of it, or type the calories.',
        action: TextAction.openCamera,
      );
    }
    return const SayStep(suggestionText);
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
}
