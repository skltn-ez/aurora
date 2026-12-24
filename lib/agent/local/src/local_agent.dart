/// The built-in offline agent: turns typed or spoken text into actions.
///
/// Pure Dart: no Flutter, no database, no network. [LocalAgent.parse] tries
/// each rule in order and returns the first result that fits, or
/// [NotUnderstood] when nothing does.
library;

import 'day_parser.dart';
import 'food_parser.dart';
import 'group_parser.dart';
import 'habit_limit_parser.dart';
import 'habit_parser.dart';
import 'habit_question_parser.dart';
import 'list_parser.dart';
import 'memory_parser.dart';
import 'models.dart';
import 'text_utils.dart';
import 'money_parser.dart';
import 'question_parser.dart';
import 'plan_parser.dart';
import 'smalltalk_parser.dart';
import 'task_parser.dart';
import 'timer_parser.dart';
import 'wish_parser.dart';
import 'reference_words.dart';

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
    final String original = plainMeridiem(text.trim());
    if (original.isEmpty) {
      return const NotUnderstood(suggestion: _suggestion);
    }
    // "can you remind me ...?" is a request, not a question: the polite
    // opening is dropped before any question check.
    final String trimmed = _stripPolite(original);

    // A password, PIN, card number or key is never stored or echoed, in any
    // sentence ("mero password 1234 ho" too). The one exception is a
    // reminder to change it ("remind me to change my password").
    final SecretKind? secret = secretKindIn(original);
    if (secret != null && !_isReminderToChangeSecret(original)) {
      return RefusedSecret(kind: secret);
    }

    final SmallTalk? talk = parseSmallTalk(trimmed);
    if (talk != null) {
      return talk;
    }

    // Timers are read before tasks, habits and meals, so "20 min timer for
    // microwave" never becomes a task.
    final LocalAgentResult? timer = parseTimer(
      trimmed,
      timerNames: context.timerNames,
    );
    if (timer != null) {
      return timer;
    }

    // Wishes are read before lists and questions, so "what am I saving for"
    // and "put 500 towards the phone" never become a task or a spending.
    final LocalAgentResult? wish = parseWish(
      trimmed,
      wishNames: context.wishNames,
      foodEntries: context.foodEntries,
    );
    if (wish != null) {
      return wish;
    }

    // A list request reads the app's own data and changes nothing.
    final LocalAgentResult? list = parseList(trimmed, now);
    if (list != null) {
      return list;
    }

    // A question never writes anything. Only the known questions answer.
    final LocalAgentResult? question = parseQuestion(trimmed);
    if (question != null) {
      return question;
    }
    final HabitQuestion? habitQuestion = parseHabitQuestion(
      trimmed,
      context.habitNames,
    );
    if (habitQuestion != null) {
      return habitQuestion;
    }
    if (_isQuestionShaped(trimmed)) {
      return const NotUnderstood(suggestion: _suggestion);
    }

    // A habit's limit or note: read only in the sentence shapes it knows.
    final LocalAgentResult? habitLimit = parseHabitLimit(trimmed, now, context);
    if (habitLimit != null) {
      return habitLimit;
    }

    if (pointsAtEarlierMessage(trimmed)) {
      return const NotUnderstood(
        asks: true,
        suggestion:
            'What should I add? Say it in one message, such as "2000 income '
            'from my brother".',
      );
    }

    // A category (group) made by words, or a task moved into one. A request
    // whose task or name is missing asks for it and saves nothing.
    if (!context.skipGroups) {
      final LocalAgentResult? groupCommand = parseGroupCommand(
        trimmed,
        context,
      );
      if (groupCommand != null) {
        return groupCommand;
      }
    }

    final String? unclearAmount = unclearAmountSuggestion(trimmed);
    if (unclearAmount != null) {
      return NotUnderstood(suggestion: unclearAmount, asks: true);
    }

    // "remind me on 32 december", "30 february", "25:00": not real times.
    if (_hasImpossibleWhen(trimmed, now)) {
      return const NotUnderstood(suggestion: _suggestion);
    }

    final Several? several =
        _trySeveral(trimmed, now, context) ??
        _trySpendingList(trimmed, now, context);
    if (several != null) {
      return several;
    }

    // "push my meeting by an hour": a shift of an existing thing. The app has
    // no shift field yet, so it is not understood rather than made a new task.
    if (_shiftPattern.hasMatch(trimmed)) {
      return const NotUnderstood(suggestion: _suggestion);
    }

    final LocalAgentResult? result =
        parseMemory(trimmed) ??
        parseMealRequest(trimmed) ??
        parseCompleteTask(trimmed) ??
        (_isMoneyRecord(trimmed)
            ? null
            : parseHabitLog(trimmed, now, context)) ??
        _parseMealOrNull(trimmed, now, context) ??
        parseMoney(trimmed, now, context) ??
        parseHabitCreate(trimmed, now, context) ??
        parseExistingTask(trimmed, now) ??
        parsePlanRequest(trimmed) ??
        parseTask(trimmed, now, context);

    return result ?? const NotUnderstood(suggestion: _suggestion);
  }

  static final RegExp _politePattern = RegExp(
    r"^(?:(?:please\s+)?(?:can|could|will|would)\s+(?:you|u)(?:\s+please)?\s+|please\s+)",
    caseSensitive: false,
  );

  /// "yeah", "ok" and "sure" before a command belong to the opening, not the
  /// task ("yeah remind me to call sam at 5 pm" is the reminder "call sam").
  static final RegExp _acknowledgement = RegExp(
    r'^(?:yeah|yes|yep|ok|okay|sure)\b[,\s]+(?='
    r'(?:please\s+)?(?:can|could|will|would)\s+(?:you|u)\b|please\s+|'
    r'(?:remind|remember|add|set|new|log|tick|check|mark|complete|finish|'
    r'delete|remove|cancel|undo)\b)',
    caseSensitive: false,
  );

  /// Drops a polite request opening and a trailing "?" from a request, so a
  /// request is judged as the command it asks for.
  static String _stripPolite(String text) {
    final String trimmed = text.trim();
    final String opened = trimmed.replaceFirst(_acknowledgement, '').trim();
    final String stripped = opened.replaceFirst(_politePattern, '').trim();
    if (stripped == trimmed) {
      return trimmed;
    }
    return stripped.replaceAll(RegExp(r'\?+$'), '').trim();
  }

  static final RegExp _shiftPattern = RegExp(
    r'^(?:push|delay|move|shift|postpone|reschedule|bump)\b.*\b(?:by|back|forward|later|earlier)\s+(?:an?|one|two|three|\d+)\s*(?:hours?|hrs?|minutes?|mins?)\b',
    caseSensitive: false,
  );

  static final RegExp _questionStart = RegExp(
    r"^(?:please\s+|hey\s+|aurora[,!\s]+)?(?:"
    r"(?:how|what|whats|what's|why|when|where|which|who|anything|any)\b|"
    r"(?:did|does|do|should|shall|is|am|are|was|were|can|could|will|would|"
    r"has|have)\s+(?:i|you|we|they|he|she|it|my|the|this|that|there|anyone|"
    r"someone|he's|she's|we'll)\b)",
    caseSensitive: false,
  );

  /// A record of money ("log 300 spent on bus"): never a habit log.
  static bool _isMoneyRecord(String text) =>
      RegExp(r'\d').hasMatch(text) &&
      RegExp(
        r'\b(?:income|received|earned|salary|spent|spend|bought|paid|kharcha)\b',
        caseSensitive: false,
      ).hasMatch(text);

  /// A sentence that asks something. The offline parser answers only the
  /// questions it knows; any other question is not understood, never a write.
  static bool _isQuestionShaped(String text) {
    return text.endsWith('?') || _questionStart.hasMatch(text);
  }

  static const Map<String, int> _maxDays = <String, int>{
    'jan': 31,
    'feb': 29,
    'mar': 31,
    'apr': 30,
    'may': 31,
    'jun': 30,
    'jul': 31,
    'aug': 31,
    'sep': 30,
    'oct': 31,
    'nov': 30,
    'dec': 31,
  };

  static final RegExp _dayMonthTextPattern = RegExp(
    r'\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?'
    r'(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\b',
    caseSensitive: false,
  );

  static final RegExp _monthDayTextPattern = RegExp(
    r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+'
    r'(\d{1,2})(?:st|nd|rd|th)?\b',
    caseSensitive: false,
  );

  static final RegExp _clockTextPattern = RegExp(r'\b(\d{1,2}):(\d{2})\b');

  /// True for a day that does not exist ("32 december", "30 february") or a
  /// clock time that does not exist ("25:00").
  static bool _hasImpossibleWhen(String text, DateTime now) {
    final String body = text.replaceAll(RegExp(r'[.!?\s]+$'), '');
    for (final RegExpMatch m in _clockTextPattern.allMatches(text)) {
      // A bad clock at the very end ("remind me to call mum at 25:00") keeps
      // the reminder at its default time, as the task tests pin.
      if (m.end == body.length && body.substring(0, m.start).endsWith('at ')) {
        continue;
      }
      if (int.parse(m.group(1)!) > 23 || int.parse(m.group(2)!) > 59) {
        return true;
      }
    }
    for (final RegExpMatch m in _dayMonthTextPattern.allMatches(text)) {
      if (_badDay(m.group(1)!, m.group(2)!, now)) {
        return true;
      }
    }
    for (final RegExpMatch m in _monthDayTextPattern.allMatches(text)) {
      if (_badDay(m.group(2)!, m.group(1)!, now)) {
        return true;
      }
    }
    return false;
  }

  static bool _badDay(String day, String month, DateTime now) {
    final int d = int.parse(day);
    final String key = month.toLowerCase().substring(0, 3);
    final int? max = _maxDays[key];
    if (d < 1 || max == null || d > max) {
      return true;
    }
    // 29 February only exists in a leap year: the next one on or after today.
    if (key == 'feb' && d == 29) {
      int year = now.year;
      if (DateTime(
        year,
        2,
        29,
      ).isBefore(DateTime(now.year, now.month, now.day))) {
        year += 1;
      }
      final bool leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
      return !leap;
    }
    return false;
  }

  /// "remind me to change my password": a task about a secret, with no value
  /// in it. Any value (digits, "is", "=" or ":") keeps the refusal.
  static bool _isReminderToChangeSecret(String text) {
    final bool asksReminder = RegExp(
      r'\b(?:remind|remember|yaad|add|set)\b|rem(?:i|e|a)?nd\s+me',
      caseSensitive: false,
    ).hasMatch(text);
    final bool changes = RegExp(
      r'\b(?:change|update|reset|renew|rotate)\b',
      caseSensitive: false,
    ).hasMatch(text);
    final bool hasValue = RegExp(
      r'\d{3,}|[=:]|\b(?:is|are|was|were)\b',
      caseSensitive: false,
    ).hasMatch(text);
    return asksReminder && changes && !hasValue;
  }

  /// "spent 200 on taxi and 150 on momo": one expense per amount. The
  /// second and later parts reuse the first verb, and a day said once
  /// applies to every part.
  static Several? _trySpendingList(
    String text,
    DateTime now,
    LocalAgentContext context,
  ) {
    final RegExpMatch? head = RegExp(
      r'^(?:i\s+)?(spent|spend|paid|pay|bought|kharcha)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (head == null) {
      return null;
    }
    final String verb = head.group(1)!;
    final List<String> parts = head
        .group(2)!
        .split(
          RegExp(r'\s+and\s+(?=(?:rs\.?\s*|npr\s+)?\d)', caseSensitive: false),
        )
        .map((String part) => part.trim())
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.length < 2) {
      return null;
    }

    final String lastPart = parts.last;
    final String? dayWords = parseDay(lastPart, now)?.span.textIn(lastPart);

    final List<LocalAgentResult> results = <LocalAgentResult>[];
    for (int i = 0; i < parts.length; i++) {
      final bool isLast = i == parts.length - 1;
      final String withDay =
          !isLast && dayWords != null && parseDay(parts[i], now) == null
          ? '${parts[i]} $dayWords'
          : parts[i];
      final LocalAgentResult parsed = parse('$verb $withDay', now, context);
      if (parsed is! AddSpending) {
        return null;
      }
      results.add(parsed);
    }
    return Several(results: List<LocalAgentResult>.unmodifiable(results));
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
