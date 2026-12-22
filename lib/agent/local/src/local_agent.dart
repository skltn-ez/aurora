/// The built-in offline agent: turns typed or spoken text into actions.
///
/// Pure Dart: no Flutter, no database, no network. [LocalAgent.parse] tries
/// each rule in order and returns the first result that fits, or
/// [NotUnderstood] when nothing does.
library;

import 'food_parser.dart';
import 'habit_parser.dart';
import 'memory_parser.dart';
import 'models.dart';
import 'money_parser.dart';
import 'question_parser.dart';
import 'task_parser.dart';

class LocalAgent {
  const LocalAgent();

  static const String _suggestion =
      'Try "remind me to ...", "I had ...", "spent ... on ...", '
      '"every day ..." or "remember that ...".';

  /// Understands [text] said at [now] and returns what to do with it.
  /// [context] carries the user's defaults (reminder time, currency,
  /// categories, habit names and custom foods).
  static LocalAgentResult parse(
    String text,
    DateTime now, [
    LocalAgentContext context = const LocalAgentContext(),
  ]) {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const NotUnderstood(suggestion: _suggestion);
    }

    final Several? several = _trySeveral(trimmed, now, context);
    if (several != null) {
      return several;
    }

    // "my pin is 4821" states a secret even without "remember": refuse it
    // before any other rule can echo or store the value.
    final SecretKind? secret = secretKindIn(trimmed);
    if (secret != null &&
        RegExp(r'\b(?:is|are|was|were)\b|=|:').hasMatch(trimmed)) {
      return RefusedSecret(kind: secret);
    }

    final LocalAgentResult? result =
        parseQuestion(trimmed) ??
        parseMemory(trimmed) ??
        _parseMealOrNull(trimmed, now, context) ??
        parseMoney(trimmed, now, context) ??
        parseCompleteTask(trimmed) ??
        parseHabitLog(trimmed, now, context) ??
        parseHabitCreate(trimmed, now, context) ??
        parseExistingTask(trimmed, now) ??
        parseTask(trimmed, now, context);

    return result ?? const NotUnderstood(suggestion: _suggestion);
  }

  static LocalAgentResult? _parseMealOrNull(
    String text,
    DateTime now,
    LocalAgentContext context,
  ) {
    final MealParseOutcome outcome = parseMeal(text, now, context);
    if (!outcome.matched) {
      return null;
    }
    return outcome.result;
  }

  /// Splits "add X to my list and remind me to Y at 6" style input into
  /// parts. Returns null when there is no clean split.
  static Several? _trySeveral(
    String text,
    DateTime now,
    LocalAgentContext context,
  ) {
    final RegExp separator = RegExp(
      r'(?:\s*,\s*|\s+)(?:and|then)\s+',
      caseSensitive: false,
    );
    final RegExp starter = RegExp(
      r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+|so\s+|um\s+)*'
      r'(?:remind|remember|forget|add|mark|complete|finish|tick|check|'
      r'log|record|delete|remove|move|change|reschedule|update|edit|'
      r'rename|retitle|undo|cancel|snooze|postpone|'
      r'spent|spend|paid|pay|bought|buy|got|'
      r'received|earned|what|whats|how|show|tell|list|see|'
      r'i\s+(?:need|want|have\s+to|will|am\s+going\s+to))\b',
      caseSensitive: false,
    );

    final List<(int, int)> cuts = <(int, int)>[];
    for (final RegExpMatch match in separator.allMatches(text)) {
      if (starter.hasMatch(text.substring(match.end))) {
        cuts.add((match.start, match.end));
      }
    }
    if (cuts.isEmpty) {
      return null;
    }

    final List<String> parts = <String>[];
    int cursor = 0;
    for (final (int start, int end) in cuts) {
      parts.add(text.substring(cursor, start).trim());
      cursor = end;
    }
    parts.add(text.substring(cursor).trim());
    parts.removeWhere((String part) => part.isEmpty);
    if (parts.length < 2) {
      return null;
    }

    final List<LocalAgentResult> results = <LocalAgentResult>[];
    for (final String part in parts) {
      final LocalAgentResult parsed = parse(part, now, context);
      if (parsed is NotUnderstood || parsed is Several) {
        return null;
      }
      results.add(parsed);
    }
    return Several(results: List<LocalAgentResult>.unmodifiable(results));
  }
}
