part of 'engine.dart';

/// How long one message waits for the AI service before the built-in parser
/// answers instead. One limit for the whole call: every service, wait and
/// request is inside it.
const Duration defaultServiceLimit = Duration(seconds: 12);

/// What one message turned out to be: the service's steps, or the built-in
/// parser's, never a mix of both.
sealed class _FirstAnswer {
  const _FirstAnswer();

  /// The steps to show, or null when this message shows nothing at all.
  List<Step>? get steps;
}

/// The service answered, and its steps are used.
final class _FirstService extends _FirstAnswer {
  const _FirstService(this.steps);

  @override
  final List<Step> steps;
}

/// The service gave nothing usable, so the parser's own steps are used,
/// silently, with no word about the service.
final class _FirstParser extends _FirstAnswer {
  const _FirstParser(this.steps);

  @override
  final List<Step> steps;
}

/// The user stopped this message. Nothing is written and nothing is shown.
final class _FirstStopped extends _FirstAnswer {
  const _FirstStopped();

  @override
  List<Step>? get steps => null;
}

/// The parser did not understand this message and the service could not
/// answer either, so the failure answer stays exactly as it was before.
final class _FirstFailed extends _FirstAnswer {
  const _FirstFailed(this.steps);

  @override
  final List<Step> steps;
}

/// The rule that picks an answer for one message.
///
/// Sending a new message and correcting an old one share it, so the order can
/// never drift apart:
///
/// 1. Nothing is saved before the choice is made.
/// 2. When a key is saved, the service is asked first for every message the
///    parser cannot settle on its own, with one limit for the whole call.
/// 3. The parser answers alone, without asking, for the messages it reads
///    whole: small talk, Undo, delete-last, and the questions it knows.
/// 4. The service's answer wins when it carries at least one action, or when
///    the parser did not understand the message, or when the user only asked
///    something.
/// 5. Words alone never lose a reminder: when the service answers without an
///    action and the parser read a clear request ("remind me to", a time, an
///    amount), only the parser's cards show. Bare words are no such request:
///    the service read them and chose to talk, so its words show.
/// 5b. When a service is set up but could not answer, bare words with no day
///    are not saved as a task either: the user is asked instead. A message that only points at an earlier one ("add it") is one
///    the parser does not understand, so there the service's words do show.
/// 6. A late answer, after a stop, is dropped rather than shown.
extension _ServiceFirst on AssistantEngine {
  /// The steps for [text], or a stopped turn, chosen by the rule above.
  ///
  /// [parsed] is the parser's reading of [text] and [steps] the plan it makes
  /// from it; both are used only when the parser wins.
  Future<_FirstAnswer> _firstAnswer({
    required String text,
    required int gen,
    required LocalAgentResult parsed,
    required Future<List<Step>> Function() steps,
    String? replaces,
    required DateTime sentAt,
  }) async {
    if (gen != _generation) return const _FirstStopped();
    // 3. Messages the parser reads whole are answered by it at once.
    if (_settledByParser(parsed)) return _FirstParser(await steps());
    if (!await _serviceAvailable()) {
      return _notFromService(parsed, steps, gen);
    }

    final RemoteOutcome<AiUnderstanding> outcome;
    try {
      final request = await _requests.build(text, replaces: replaces);
      final token = AiCancelToken();
      _remoteToken = token;
      try {
        // 2. One limit for the whole call.
        outcome = await remote.understand(
          request,
          cancel: token,
          limit: serviceLimit,
        );
      } finally {
        if (identical(_remoteToken, token)) _remoteToken = null;
      }
    } catch (_) {
      // Any trouble while asking is read as a service that could not answer.
      if (gen != _generation) return const _FirstStopped();
      return _notFromService(parsed, steps, gen, failed: true);
    }
    // 6. A late answer, after a stop, is dropped rather than shown.
    if (gen != _generation) return const _FirstStopped();

    switch (outcome) {
      case RemoteCancelled():
        return const _FirstStopped();
      case RemoteAnswered(:final value):
        return _firstFromService(
          value,
          parsed,
          text,
          steps,
          gen,
          sentAt: sentAt,
        );
      case RemoteRefused():
      case RemoteUnavailable():
        return _notFromService(parsed, steps, gen, failure: outcome);
    }
  }

  /// The answer when the service gave nothing usable: the parser silently,
  /// but only when it has something of its own. A message it did not
  /// understand keeps the failure answer it had before.
  Future<_FirstAnswer> _notFromService(
    LocalAgentResult parsed,
    Future<List<Step>> Function() steps,
    int gen, {
    RemoteOutcome<AiUnderstanding>? failure,
    bool failed = false,
  }) async {
    // 5b. Bare words are only a guess: ask, never save them.
    // With no service at all the parser stays the only reader.
    final asked = failed || failure != null;
    if (asked && _onlyGuesses(parsed, const {TaskBasis.guess})) {
      parsed = NotUnderstood(
        suggestion: askToAdd(_guessedTitle(parsed)),
        asks: true,
      );
    }
    if (_foodAdviceQuestion(parsed)) {
      return _FirstParser(await steps());
    }
    if (!_needsService(parsed)) return _FirstParser(await steps());
    final RemoteOutcome<AiUnderstanding> outcome =
        failure ??
        RemoteUnavailable<AiUnderstanding>(
          failed
              ? RemoteUnavailableReason.failed
              : RemoteUnavailableReason.noKey,
          failed ? 'The AI service had a problem.' : noServiceMessage,
        );
    final failureSteps =
        await _stepsFor(outcome, parsed, await _currency(), '') ??
        const <Step>[];
    if (gen != _generation) return const _FirstStopped();
    return _FirstFailed(failureSteps);
  }

  /// The choice for one service answer, which may still be words alone.
  Future<_FirstAnswer> _firstFromService(
    AiUnderstanding value,
    LocalAgentResult parsed,
    String text,
    Future<List<Step>> Function() steps,
    int gen, {
    required DateTime sentAt,
  }) async {
    final serviceSteps = await _stepsFromAnswer(
      value,
      currency: await _currency(),
      parsed: parsed,
      text: text,
      sentAt: sentAt,
    );
    if (gen != _generation) return const _FirstStopped();

    // 4. A real action, an unseen message, or a question: the service wins.
    if (serviceSteps.any(_savesSomething) ||
        _needsService(parsed) ||
        _onlyGuesses(parsed, const {TaskBasis.guess, TaskBasis.dayOnly}) ||
        isOnlyQuestion(text)) {
      return _FirstService(serviceSteps);
    }
    final parserSteps = await steps();
    if (gen != _generation) return const _FirstStopped();
    if (!parserSteps.any(_savesSomething)) return _FirstService(serviceSteps);
    // 5. Words alone while the parser holds a real change: the cards stand.
    return _FirstParser(parserSteps);
  }

  /// True when the parser reads this message whole and needs no service:
  /// small talk, Undo, delete-last, and the questions it knows.
  bool _settledByParser(LocalAgentResult r) => switch (r) {
    SmallTalk() ||
    UndoLast() ||
    DeleteLast() ||
    HabitQuestion() ||
    StartTimer() ||
    ChangeTimer() ||
    TimerQuestion() ||
    WishQuestion() ||
    ListItems() ||
    Question(advice: false) ||
    ListFacts() => true,
    Several(:final results) =>
      results.isNotEmpty && results.every(_settledByParser),
    _ => false,
  };

  bool _foodAdviceQuestion(LocalAgentResult r) => switch (r) {
    Question(kind: QuestionKind.foodLeft, advice: true) => true,
    Several(:final results) => results.any(_foodAdviceQuestion),
    _ => false,
  };

  /// True when the parser cannot settle this message by itself, so a failure
  /// answer is the honest one: it did not understand, or it does not know the
  /// food.
  bool _needsService(LocalAgentResult r) =>
      r is NotUnderstood || _unknownFood(r);

  /// True when all the parser has is a task read from bare words.
  bool _onlyGuesses(LocalAgentResult r, Set<TaskBasis> bases) => switch (r) {
    AddTask(:final basis) => bases.contains(basis),
    Several(:final results) =>
      results.isNotEmpty && results.every((r) => _onlyGuesses(r, bases)),
    _ => false,
  };

  String _guessedTitle(LocalAgentResult r) => switch (r) {
    AddTask(:final title) => title,
    Several(:final results) when results.isNotEmpty => _guessedTitle(
      results.first,
    ),
    _ => '',
  };

  /// True for the steps that change saved data, or wait to: a reminder that
  /// only misses its title is kept too.
  bool _savesSomething(Step step) => switch (step) {
    ActStep() ||
    UndoLastStep() ||
    AskTitleStep() ||
    AskTimerLengthStep() ||
    AskTimerPickStep() ||
    AskWishPriceStep() ||
    AskWishDurationStep() ||
    AskWishPickStep() => true,
    _ => false,
  };

  /// True when a service can be asked at all right now.
  Future<bool> _serviceAvailable() async {
    try {
      return (await remote.order()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}

/// The question for bare words that may or may not be a task.
String askToAdd(String title) =>
    'If you want this as a task, say "add $title".';

/// What the failure answer says when there is no service to ask.
const String noServiceMessage = 'No AI key is saved.';
