/// Finds a message whose day can mean two things, and rewrites it once the
/// user has said which day it is.
///
/// Two cases ask: "tomorrow" said in the small hours, when it is often the
/// morning still to come, and "tomorrow" beside "every Wednesday" when
/// tomorrow is another weekday.
library;

import 'package:aurora/assistant/cards.dart' show weekdayName;
import 'package:aurora/data/data.dart' show addDays, parseDay, weekdayOf;

/// Before this hour the day has changed on the clock but often not for the
/// person who is still awake.
const int smallHoursEnd = 4;

const List<String> _weekdays = <String>[
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

const String _oneDay = '(?:mon|tues|wednes|thurs|fri|satur|sun)day';

final RegExp _tomorrow = RegExp(
  r'\b(?:tomorrow|tommorow|tomorow|tmrw|tmr)\b',
  caseSensitive: false,
);

final RegExp _weekday = RegExp('\\b($_oneDay)s?\\b', caseSensitive: false);

/// "every Wednesday", "every Monday and Friday".
final RegExp _every = RegExp(
  '\\bevery\\s+$_oneDay(?:(?:\\s*,\\s*(?:and\\s+)?|\\s+and\\s+)$_oneDay)*',
  caseSensitive: false,
);

/// What to do with one message before it is read.
class DayCheck {
  const DayCheck._({required this.text, this.question});

  /// The message to read. "tomorrow" is a date when only one day fits.
  final String text;

  /// What to ask first, or null when the day is clear.
  final String? question;
}

/// Checks [text] said at [hour] on [today] (`yyyy-MM-dd`).
DayCheck checkDay(String text, {required String today, required int hour}) {
  final clear = DayCheck._(text: text);
  if (!_tomorrow.hasMatch(text)) return clear;
  final next = addDays(today, 1);
  final late = hour < smallHoursEnd;
  final candidates = <String>[if (late) today, next];

  final every = _every.firstMatch(text);
  final said = every == null ? _daysIn(text) : _daysIn(every.group(0)!);
  if (said.isNotEmpty) {
    final fits = [
      for (final d in candidates)
        if (said.contains(weekdayOf(d))) d,
    ];
    if (fits.length == 1) {
      return late ? DayCheck._(text: _withDay(text, fits.single, null)) : clear;
    }
    if (fits.isEmpty && every != null) {
      final names = [for (final d in candidates) weekdayName(d)];
      return DayCheck._(
        text: text,
        question: late
            ? 'It is just after midnight, so "tomorrow" could be '
                  '${names.first} or ${names.last}, but you also said '
                  '${_lowerFirst(every.group(0)!)}. Which day of the week '
                  'is it on?'
            : 'Tomorrow is ${names.last}, but you also said '
                  '${_lowerFirst(every.group(0)!)}. Which day of the week '
                  'is it on?',
      );
    }
  }
  if (!late) return clear;
  return DayCheck._(
    text: text,
    question:
        'It is just after midnight. Do you mean today, ${longDay(today)}, '
        'or ${longDay(next)}?',
  );
}

/// [original] with the day the user picked in [answer], or null when the
/// answer names no single day.
String? answerDay(String original, String answer, {required String today}) {
  final words = answer.trim().toLowerCase();
  // A long message is a new request, not an answer.
  if (words.split(RegExp(r'\s+')).length > 6) return null;
  final days = _daysIn(words);
  String? day;
  if (days.length == 1) {
    day = today;
    while (weekdayOf(day!) != days.single) {
      day = addDays(day, 1);
    }
  } else if (days.isEmpty) {
    final isToday = RegExp(r'\b(?:today|this morning|later today)\b')
        .hasMatch(words);
    final isNext = _tomorrow.hasMatch(words);
    if (isToday != isNext) day = isToday ? today : addDays(today, 1);
  }
  if (day == null) return null;
  return _withDay(original, day, _every.firstMatch(original)?.group(0));
}

/// Puts [day] where "tomorrow" stands. When [every] names other weekdays, it
/// becomes the weekday of [day].
String _withDay(String text, String day, String? every) {
  var out = text.replaceAll(_tomorrow, 'on ${longDay(day)}');
  if (every != null && !_daysIn(every).contains(weekdayOf(day))) {
    out = out.replaceFirst(every, 'every ${weekdayName(day)}');
  }
  return out;
}

Set<int> _daysIn(String text) => {
  for (final m in _weekday.allMatches(text))
    _weekdays.indexOf(m.group(1)!.toLowerCase()),
};

String _lowerFirst(String s) => s[0].toLowerCase() + s.substring(1);

/// "Thursday 24 December".
String longDay(String day) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final p = parseDay(day);
  return '${weekdayName(day)} ${p.day} ${months[p.month - 1]}';
}
