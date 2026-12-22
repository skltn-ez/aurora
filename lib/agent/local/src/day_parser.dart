/// Internal day-name and calendar-day parsing for the local agent.
library;

import 'models.dart';

DateTime dateOnly(DateTime value) {
  if (value.isUtc) {
    return DateTime.utc(value.year, value.month, value.day);
  }
  return DateTime(value.year, value.month, value.day);
}

DateTime addDays(DateTime date, int days) {
  if (date.isUtc) {
    return DateTime.utc(date.year, date.month, date.day + days);
  }
  return DateTime(date.year, date.month, date.day + days);
}

DateTime combineDateAndTime(DateTime date, LocalTime time) {
  if (date.isUtc) {
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
  }
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// The same day-of-month in the next month, skipping months where it does
/// not exist (for example the 31st).
DateTime nextMonthSameDay(DateTime date) {
  int year = date.year;
  int month = date.month + 1;
  if (month > 12) {
    month = 1;
    year += 1;
  }
  for (int i = 0; i < 48; i++) {
    final DateTime candidate = date.isUtc
        ? DateTime.utc(year, month, date.day)
        : DateTime(year, month, date.day);
    if (candidate.month == month && candidate.day == date.day) {
      return candidate;
    }
    month += 1;
    if (month > 12) {
      month = 1;
      year += 1;
    }
  }
  return addDays(date, 1);
}

class DayMatch {
  const DayMatch({
    required this.date,
    required this.span,
    this.weekday = false,
    this.explicitDate = false,
    this.defaultTime,
    this.periodHint,
  });

  final DateTime date;
  final AgentSpan span;

  /// True when the day came from a weekday name, not a fixed date.
  final bool weekday;

  /// True for "on the 5th" style matches, which roll to next month (not the
  /// next day) when the time has already passed.
  final bool explicitDate;
  final LocalTime? defaultTime;
  final String? periodHint;
}

const Map<String, int> _weekdayNumbers = <String, int>{
  'monday': DateTime.monday,
  'mon': DateTime.monday,
  'tuesday': DateTime.tuesday,
  'tues': DateTime.tuesday,
  'tue': DateTime.tuesday,
  'wednesday': DateTime.wednesday,
  'wed': DateTime.wednesday,
  'thursday': DateTime.thursday,
  'thurs': DateTime.thursday,
  'thur': DateTime.thursday,
  'thu': DateTime.thursday,
  'friday': DateTime.friday,
  'fri': DateTime.friday,
  'saturday': DateTime.saturday,
  'sat': DateTime.saturday,
  'sunday': DateTime.sunday,
  'sun': DateTime.sunday,
};

final RegExp _dayOfMonthPattern = RegExp(
  r'\b(?:(?:on|by)\s+)?the\s+(\d{1,2})(?:st|nd|rd|th)?\b|'
  r'\b(?:(?:on|by)\s+)(\d{1,2})(?:st|nd|rd|th)\b',
  caseSensitive: false,
);

/// English month names, abbreviated or full ("dec", "december", "sept").
const String _monthNames =
    r'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|'
    r'jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|'
    r'nov(?:ember)?|dec(?:ember)?';

/// "25 dec", "3rd of january", "on the 5th of march".
final RegExp _dayMonthPattern = RegExp(
  '\\b(?:(?:on|by)\\s+)?(?:the\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+'
  '(?:of\\s+)?($_monthNames)\\b',
  caseSensitive: false,
);

/// "dec 25", "december 25th", "on jan 3".
final RegExp _monthDayPattern = RegExp(
  '\\b(?:(?:on|by)\\s+)?(?:the\\s+)?($_monthNames)\\s+'
  '(\\d{1,2})(?:st|nd|rd|th)?\\b(?!\\d)',
  caseSensitive: false,
);

/// "12/25" or "25/12": only a date when exactly one side is above 12.
/// A leading "on"/"by" belongs to the date so it does not stay in a title.
final RegExp _slashDatePattern = RegExp(
  r'\b(?:(?:on|by)\s+)?(\d{1,2})/(\d{1,2})\b',
  caseSensitive: false,
);

/// "5 o'clock" is a time, never the 5th of the month.
final RegExp _oclockAheadPattern = RegExp(
  r"^\s*o['’]?clock\b",
  caseSensitive: false,
);

int? _monthNumber(String raw) {
  const Map<String, int> months = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };
  final String key = raw.toLowerCase();
  return months[key.length >= 3 ? key.substring(0, 3) : key];
}

/// Builds a month-name date: this year, rolling to next year when the day
/// has already passed. Returns null for impossible dates like 31 feb.
DayMatch? _namedDateMatch(int day, int month, AgentSpan span, DateTime now) {
  if (day < 1 || day > 31 || month < 1 || month > 12) {
    return null;
  }
  final DateTime today = dateOnly(now);
  DateTime candidate = now.isUtc
      ? DateTime.utc(now.year, month, day)
      : DateTime(now.year, month, day);
  if (candidate.month != month || candidate.day != day) {
    return null;
  }
  if (dateOnly(candidate).isBefore(today)) {
    candidate = now.isUtc
        ? DateTime.utc(now.year + 1, month, day)
        : DateTime(now.year + 1, month, day);
    if (candidate.month != month || candidate.day != day) {
      return null;
    }
  }
  return DayMatch(date: candidate, span: span);
}

final RegExp _tomorrowPartPattern = RegExp(
  r'\btomorrow\s+(morning|afternoon|evening|night)\b',
  caseSensitive: false,
);

final RegExp _todayPartPattern = RegExp(
  r'\b(today|tonight)\s+(morning|afternoon|evening|night)\b',
  caseSensitive: false,
);

final RegExp _thisPartPattern = RegExp(
  r'\bthis\s+(morning|afternoon|evening|night)\b',
  caseSensitive: false,
);

final RegExp _simpleDayPattern = RegExp(
  r'\b(tomorrow|today|tonight|yesterday)\b',
  caseSensitive: false,
);

final RegExp _weekdayPattern = RegExp(
  r'\b(?:(next|this|on|by|due)\s+)?'
  r'(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|'
  r'friday|fri|saturday|sat|sunday|sun)\b',
  caseSensitive: false,
);

LocalTime? _partDefault(String part) {
  return switch (part.toLowerCase()) {
    'morning' => const LocalTime(8, 0),
    'afternoon' => const LocalTime(13, 0),
    'evening' => const LocalTime(19, 0),
    'night' => const LocalTime(21, 0),
    _ => null,
  };
}

String? _partPeriod(String part) {
  return switch (part.toLowerCase()) {
    'morning' => 'am',
    'afternoon' => 'pm',
    'evening' => 'pm',
    'night' => 'pm',
    _ => null,
  };
}

DayMatch? parseDay(String text, DateTime now) {
  final DateTime today = dateOnly(now);

  final RegExpMatch? dayMonth = _dayMonthPattern.firstMatch(text);
  if (dayMonth != null) {
    final int? day = int.tryParse(dayMonth.group(1)!);
    final int? month = _monthNumber(dayMonth.group(2)!);
    if (day != null && month != null) {
      final DayMatch? match = _namedDateMatch(
        day,
        month,
        AgentSpan(dayMonth.start, dayMonth.end),
        now,
      );
      if (match != null) {
        return match;
      }
    }
  }

  final RegExpMatch? monthDay = _monthDayPattern.firstMatch(text);
  if (monthDay != null) {
    final int? month = _monthNumber(monthDay.group(1)!);
    final int? day = int.tryParse(monthDay.group(2)!);
    if (day != null && month != null) {
      final DayMatch? match = _namedDateMatch(
        day,
        month,
        AgentSpan(monthDay.start, monthDay.end),
        now,
      );
      if (match != null) {
        return match;
      }
    }
  }

  final RegExpMatch? slash = _slashDatePattern.firstMatch(text);
  if (slash != null) {
    final int first = int.parse(slash.group(1)!);
    final int second = int.parse(slash.group(2)!);
    int? day;
    int? month;
    if (first > 12 && second <= 12) {
      day = first;
      month = second;
    } else if (second > 12 && first <= 12) {
      month = first;
      day = second;
    }
    if (day != null && month != null) {
      final DayMatch? match = _namedDateMatch(
        day,
        month,
        AgentSpan(slash.start, slash.end),
        now,
      );
      if (match != null) {
        return match;
      }
    }
  }

  for (final RegExpMatch monthDayNum in _dayOfMonthPattern.allMatches(text)) {
    // "the 5 o'clock" names a time; the day-of-month reading is wrong.
    if (_oclockAheadPattern.hasMatch(text.substring(monthDayNum.end))) {
      continue;
    }
    final String raw = monthDayNum.group(1) ?? monthDayNum.group(2)!;
    final int day = int.parse(raw);
    if (day >= 1 && day <= 31) {
      // This month when the day is still ahead, otherwise the next month.
      int year = now.year;
      int month = now.month;
      if (day < now.day) {
        month += 1;
        if (month > 12) {
          month = 1;
          year += 1;
        }
      }
      DateTime? target;
      for (int i = 0; i < 48; i++) {
        final DateTime candidate = now.isUtc
            ? DateTime.utc(year, month, day)
            : DateTime(year, month, day);
        if (candidate.month == month && candidate.day == day) {
          target = candidate;
          break;
        }
        month += 1;
        if (month > 12) {
          month = 1;
          year += 1;
        }
      }
      if (target != null) {
        return DayMatch(
          date: target,
          span: AgentSpan(monthDayNum.start, monthDayNum.end),
          explicitDate: true,
        );
      }
    }
  }

  final RegExpMatch? tomorrowPart = _tomorrowPartPattern.firstMatch(text);
  if (tomorrowPart != null) {
    final String part = tomorrowPart.group(1)!;
    return DayMatch(
      date: addDays(today, 1),
      span: AgentSpan(tomorrowPart.start, tomorrowPart.end),
      defaultTime: _partDefault(part),
      periodHint: _partPeriod(part),
    );
  }

  final RegExpMatch? todayPart = _todayPartPattern.firstMatch(text);
  if (todayPart != null) {
    final String part = todayPart.group(2)!;
    return DayMatch(
      date: today,
      span: AgentSpan(todayPart.start, todayPart.end),
      defaultTime: _partDefault(part),
      periodHint: _partPeriod(part),
    );
  }

  final RegExpMatch? thisPart = _thisPartPattern.firstMatch(text);
  if (thisPart != null) {
    final String part = thisPart.group(1)!;
    return DayMatch(
      date: today,
      span: AgentSpan(thisPart.start, thisPart.end),
      defaultTime: _partDefault(part),
      periodHint: _partPeriod(part),
    );
  }

  final RegExpMatch? simple = _simpleDayPattern.firstMatch(text);
  if (simple != null) {
    final String word = simple.group(1)!.toLowerCase();
    if (word == 'yesterday') {
      return DayMatch(
        date: addDays(today, -1),
        span: AgentSpan(simple.start, simple.end),
      );
    }
    if (word == 'tomorrow') {
      return DayMatch(
        date: addDays(today, 1),
        span: AgentSpan(simple.start, simple.end),
      );
    }
    if (word == 'tonight') {
      return DayMatch(
        date: today,
        span: AgentSpan(simple.start, simple.end),
        defaultTime: const LocalTime(20, 0),
        periodHint: 'pm',
      );
    }
    return DayMatch(date: today, span: AgentSpan(simple.start, simple.end));
  }

  final RegExpMatch? weekday = _weekdayPattern.firstMatch(text);
  if (weekday != null) {
    final String? modifier = weekday.group(1)?.toLowerCase();
    final String name = weekday.group(2)!.toLowerCase();
    final int? targetDay = _weekdayNumbers[name];
    if (targetDay != null) {
      int daysAhead = (targetDay - now.weekday) % 7;
      if (daysAhead < 0) {
        daysAhead += 7;
      }
      if (modifier == 'next' && daysAhead == 0) {
        daysAhead = 7;
      }
      return DayMatch(
        date: addDays(today, daysAhead),
        span: AgentSpan(weekday.start, weekday.end),
        weekday: true,
      );
    }
  }

  return null;
}

/// Weekday number (1 Monday to 7 Sunday) for a full or short English name.
int? weekdayNumber(String raw) => _weekdayNumbers[raw.toLowerCase()];

/// Weekday number for the short stems used in repeat phrases
/// ("mon", "tues", "wednes", "thurs", "fri", "satur", "sun").
int? weekdayStemNumber(String stem) {
  return switch (stem.toLowerCase()) {
    'mon' => DateTime.monday,
    'tues' => DateTime.tuesday,
    'wednes' => DateTime.wednesday,
    'thurs' => DateTime.thursday,
    'fri' => DateTime.friday,
    'satur' => DateTime.saturday,
    'sun' => DateTime.sunday,
    _ => null,
  };
}
