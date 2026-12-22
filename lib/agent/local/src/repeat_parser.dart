/// Internal repeat-phrase parsing ("every day", "every mon and fri") for the
/// local agent.
library;

import 'day_parser.dart';
import 'models.dart';

class ParsedRepeat {
  const ParsedRepeat({
    required this.repeat,
    required this.span,
    this.periodHint,
    this.defaultTime,
  });

  final TaskRepeat repeat;
  final AgentSpan span;

  /// 'am' or 'pm' implied by words like "every morning" or "every night".
  final String? periodHint;

  /// Suggested clock time when the phrase names a part of day.
  final LocalTime? defaultTime;
}

/// Day stems, longest first so "thurs" wins over "thur" and "tues" over "tue".
const String _dayStem =
    '(?:mon|tues|tue|wednes|wed|thurs|thur|thu|fri|satur|sat|sun)';

/// "every ...", "each ...", and the romanised "har ..." (every).
/// Weekday lists may be separated by commas, "and" or just spaces:
/// "every mon, wed and fri", "every mon wed fri".
final RegExp _repeatPattern = RegExp(
  '\\b(?:(?:every|each|har)\\s+(?:$partWordsSrc|days?|din|weekdays?|'
  'weekends?)|'
  '(?:every|each)\\s+$_dayStem(?:day)?\\b'
  '(?:(?:\\s*,\\s*|\\s+and\\s+|\\s*,\\s*and\\s+|\\s+)$_dayStem(?:day)?\\b'
  ')*|daily|everyday)\\b',
  caseSensitive: false,
);

/// A part of day right after a weekday repeat: "every thursday night".
final RegExp _repeatTailPattern = RegExp(
  '^\\s+($partWordsSrc)\\b',
  caseSensitive: false,
);

/// The part-of-day word inside a repeat phrase.
final RegExp _repeatPartPattern = RegExp(
  '\\b($partWordsSrc)\\b',
  caseSensitive: false,
);

final RegExp _weekdayStemPattern = RegExp(
  '\\b$_dayStem(?:day)?\\b',
  caseSensitive: false,
);

int? _stemNumber(String stem) {
  return switch (stem.toLowerCase()) {
    'mon' => DateTime.monday,
    'tue' || 'tues' => DateTime.tuesday,
    'wed' || 'wednes' => DateTime.wednesday,
    'thu' || 'thur' || 'thurs' => DateTime.thursday,
    'fri' => DateTime.friday,
    'sat' || 'satur' => DateTime.saturday,
    'sun' => DateTime.sunday,
    _ => null,
  };
}

ParsedRepeat? parseRepeat(String text) {
  final RegExpMatch? match = _repeatPattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  String phrase = match.group(0)!.toLowerCase();
  int end = match.end;
  final RegExpMatch? tail = _repeatTailPattern.firstMatch(text.substring(end));
  if (tail != null) {
    phrase = '$phrase ${tail.group(0)!.trim()}';
    end += tail.group(0)!.length;
  }
  final AgentSpan span = AgentSpan(match.start, end);

  String? periodHint;
  LocalTime? defaultTime;
  final RegExpMatch? partWord = _repeatPartPattern.firstMatch(phrase);
  if (partWord != null) {
    switch (partKey(partWord.group(1)!)) {
      case 'morning':
        periodHint = 'am';
        defaultTime = const LocalTime(8, 0);
      case 'afternoon':
        periodHint = 'pm';
        defaultTime = const LocalTime(13, 0);
      case 'evening':
        periodHint = 'pm';
        defaultTime = const LocalTime(19, 0);
      default:
        periodHint = 'pm';
        defaultTime = const LocalTime(21, 0);
    }
  }

  final Set<int> namedDays = <int>{};
  for (final RegExpMatch dayMatch in _weekdayStemPattern.allMatches(phrase)) {
    final String stem = dayMatch
        .group(0)!
        .replaceFirst(RegExp(r'day$', caseSensitive: false), '');
    final int? number = _stemNumber(stem);
    if (number != null) {
      namedDays.add(number);
    }
  }

  final TaskRepeat repeat;
  if (namedDays.isNotEmpty) {
    repeat = TaskRepeat.weekly(namedDays);
  } else if (phrase.contains('weekday')) {
    repeat = const TaskRepeat.weekdays();
  } else if (phrase.contains('weekend')) {
    repeat = TaskRepeat.weekly(<int>{DateTime.saturday, DateTime.sunday});
  } else {
    repeat = const TaskRepeat.daily();
  }

  return ParsedRepeat(
    repeat: repeat,
    span: span,
    periodHint: periodHint,
    defaultTime: defaultTime,
  );
}
