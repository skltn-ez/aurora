/// Whole-message list requests ("list the tasks for today", "what did I
/// spend this week") for the built-in agent. Only the app's own data answers
/// them; the sentence itself never changes anything.
library;

import 'day_parser.dart';
import 'models.dart';

const String _weekdaySrc =
    'monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|'
    'friday|fri|saturday|sat|sunday|sun';

const String _daySrc =
    'today|tonight|tomorrow|yesterday|this week|this month|$_weekdaySrc';

/// An optional "for today" / "on friday" / "tomorrow" ending.
const String _tail = '(?:(?:\\s+(?:for|on))?\\s+(?<day>$_daySrc))?';

String _norm(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[?!.]+$'), '');

String _key(DateTime day) {
  final String m = day.month.toString().padLeft(2, '0');
  final String d = day.day.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-$m-$d';
}

/// The day a word means. With [past], a weekday is the last one, because
/// food and money questions are about what already happened.
DateTime _dayOf(String? word, DateTime now, {required bool past}) {
  final DateTime today = dateOnly(now);
  if (word == null) return today;
  final DateTime day = parseDay(word, now)?.date ?? today;
  final bool weekday = word != 'tomorrow' && word != 'tonight';
  return past && weekday && day.isAfter(today) ? addDays(day, -7) : day;
}

ListItems? _result(
  RegExpMatch? m,
  ListKind kind,
  DateTime now, {
  bool range = false,
}) {
  if (m == null) return null;
  final String? dayWord = m.namedGroup('day');
  if (!range && (dayWord == 'this week' || dayWord == 'this month')) {
    return null;
  }
  final DateTime today = dateOnly(now);
  if (range) {
    final ({DateTime from, DateTime to}) span;
    switch (dayWord) {
      case 'this week':
        final DateTime monday = addDays(
          today,
          -(today.weekday - DateTime.monday),
        );
        span = (from: monday, to: addDays(monday, 6));
      case 'this month':
        final int lastDay = today.isUtc
            ? DateTime.utc(today.year, today.month + 1, 0).day
            : DateTime(today.year, today.month + 1, 0).day;
        span = (
          from: today.isUtc
              ? DateTime.utc(today.year, today.month, 1)
              : DateTime(today.year, today.month, 1),
          to: today.isUtc
              ? DateTime.utc(today.year, today.month, lastDay)
              : DateTime(today.year, today.month, lastDay),
        );
      default:
        final DateTime day = _dayOf(dayWord, now, past: true);
        span = (from: day, to: day);
    }
    final String from = _key(span.from);
    final String to = _key(span.to);
    return ListItems(kind: kind, day: from, endDay: to == from ? null : to);
  }
  final DateTime day = _dayOf(dayWord, now, past: kind == ListKind.meals);
  return ListItems(kind: kind, day: _key(day));
}

/// A list request, or null when the message is anything else.
ListItems? parseList(String text, DateTime now) {
  final String low = _norm(text);
  if (low.isEmpty) return null;

  // Spending. "how much did I spend" keeps the budget answer.
  final RegExpMatch? spend = RegExp(
    '^(?:'
    'what\\s+(?:did|have)\\s+i\\s+spen[dt](?:\\s+on)?$_tail|'
    '(?:show|list|see|tell\\s+me|give\\s+me)(?:\\s+me)?'
    '(?:\\s+my|\\s+the)?\\s+spending$_tail|'
    '(?:my|the)\\s+spending$_tail'
    r')$',
  ).firstMatch(low);
  if (spend != null) {
    return _result(spend, ListKind.spending, now, range: true);
  }

  // Meals.
  final RegExpMatch? meal = RegExp(
    '^(?:'
    'what\\s+(?:did\\s+i\\s+eat|have\\s+i\\s+eaten|did\\s+i\\s+have)$_tail|'
    '(?:show|list|see|tell\\s+me|give\\s+me)(?:\\s+me)?'
    '(?:\\s+my|\\s+the)?\\s+meals?$_tail|'
    '(?:my|the)\\s+meals?$_tail'
    r')$',
  ).firstMatch(low);
  if (meal != null) return _result(meal, ListKind.meals, now);

  // Habits.
  final RegExpMatch? habit = RegExp(
    '^(?:'
    '(?:show|list|see|tell\\s+me|give\\s+me)(?:\\s+me)?'
    '(?:\\s+my|\\s+the)?\\s+habits?$_tail|'
    '(?:my|the)\\s+habits?$_tail|'
    'which\\s+habits(?:\\s+are)?\\s+left$_tail|'
    'which\\s+habits(?:\\s+are\\s+due)?$_tail|'
    'what\\s+habits(?:\\s+do\\s+i\\s+have|\\s+are\\s+left)?$_tail'
    r')$',
  ).firstMatch(low);
  if (habit != null) return _result(habit, ListKind.habits, now);

  // Events.
  final RegExpMatch? event = RegExp(
    '^(?:'
    '(?:show|list|see|tell\\s+me|give\\s+me)(?:\\s+me)?'
    '(?:\\s+my|\\s+the)?\\s+(?:calendar\\s+)?events?$_tail|'
    '(?:my|the)\\s+(?:calendar\\s+)?events?$_tail|'
    'what\\s+are(?:\\s+all)?(?:\\s+my|\\s+the)?\\s+(?:calendar\\s+)?events?$_tail'
    r')$',
  ).firstMatch(low);
  if (event != null) return _result(event, ListKind.events, now);

  // Tasks.
  final RegExpMatch? task = RegExp(
    '^(?:'
    '(?:show|list|see|tell\\s+me|give\\s+me)(?:\\s+me)?(?:\\s+all)?'
    '(?:\\s+my|\\s+the)?\\s+tasks?$_tail|'
    '(?:my|the)\\s+tasks?$_tail|'
    'what\\s+are(?:\\s+all)?(?:\\s+my|\\s+the)?\\s+tasks?$_tail'
    r')$',
  ).firstMatch(low);
  if (task != null) return _result(task, ListKind.tasks, now);

  // The whole day: tasks and events together.
  final RegExpMatch? day = RegExp(
    '^(?:'
    'what\\s+do\\s+i\\s+have(?:\\s+to\\s+do)?$_tail|'
    'what\\s+have\\s+i\\s+got$_tail|'
    'what(?:\'s|\\s+is)\\s+(?:on|happening|planned|due)(?:\\s+my\\s+calendar)?$_tail|'
    '(?:show|list|see)(?:\\s+me)?\\s+(?:my\\s+)?day$_tail'
    r')$',
  ).firstMatch(low);
  if (day != null) return _result(day, ListKind.day, now);

  return null;
}
