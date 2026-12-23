/// Internal clock-time parsing and "when" resolution for the local agent.
library;

import 'day_parser.dart';
import 'models.dart';

export 'day_parser.dart';

class ParsedWhen {
  ParsedWhen({
    required this.day,
    required this.time,
    required this.hasDay,
    required this.hasTime,
    required this.explicitWeekday,
    required this.spans,
    required this.covered,
    this.relative = false,
  });

  final DateTime day;
  final LocalTime? time;
  final bool hasDay;
  final bool hasTime;
  final bool explicitWeekday;

  /// True when the time came from "in N minutes/hours", meaning the
  /// reminder should ring exactly then (lead 0), not early.
  final bool relative;

  /// One visible span for highlighting time words.
  final AgentSpan? spans;

  /// Every token range to remove from the title (repeat/time words).
  final List<AgentSpan> covered;
}

class _ClockMatch {
  const _ClockMatch(this.time, this.span);

  final LocalTime time;
  final AgentSpan span;
}

final RegExp _relativePattern = RegExp(
  r'\bin\s+(\d+|an?|one|two|too|three|four|for|five|six|seven|eight|nine|'
  r'ten)\s*'
  r'(minutes?|mins?|hours?|hrs?|days?|weeks?|months?)\b'
  // "in 3 days time", but not "in 3 days time to ...".
  r"(?:'?\s+time(?=\s*(?:[.!,]|at\b|$)))?",
  caseSensitive: false,
);

int? _wordNumber(String raw) {
  const Map<String, int> values = <String, int>{
    'a': 1,
    'an': 1,
    'one': 1,
    'two': 2,
    // Misheard clock words: "too" for "two", "for" for "four".
    'too': 2,
    'three': 3,
    'four': 4,
    'for': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
  };
  return int.tryParse(raw) ?? values[raw.toLowerCase()];
}

/// Digits or clock-hour words ("half past three", "five o'clock"). "too"
/// and "for" are the usual mishearings of "two" and "four", but only right
/// after a word that leads to a time: "wait for pm approval" has no hour.
const String _hourToken =
    r'(?:\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|'
    r'eleven|twelve|(?<=\b(?:at|past|to|from|until|till)\s)(?:too|for))';

/// What may follow an hour said as a word after "at". Without this, "look at
/// two flats" would be a time.
const String _afterWordHour =
    r"(?=\s*(?:$|[.,!?;]|\b(?:o['’]?clock|am|pm|sharp|today|tonight|tomorrow|"
    r'tmrw|on|in|every|each|and|then|to|for|with|please|this|next|monday|'
    r'tuesday|wednesday|thursday|friday|saturday|sunday)\b))';

final RegExp _colonClockPattern = RegExp(
  r'\b(?:at\s+)?(\d{1,2}):(\d{2})\s*(am|pm|a\.m\.|p\.m\.)?\b',
  caseSensitive: false,
);

final RegExp _ampmClockPattern = RegExp(
  '\\b(?:at\\s+)?($_hourToken)\\s*(am|pm|a\\.m\\.|p\\.m\\.)\\b',
  caseSensitive: false,
);

final RegExp _atHourPattern = RegExp(
  "\\bat\\s+(\\d{1,2}|$_hourToken$_afterWordHour)(?::(\\d{2}))?"
  "(?:\\s*o['’]?clock)?\\b",
  caseSensitive: false,
);

final RegExp _fractionClockPattern = RegExp(
  r'\b(?:at\s+)?(half\s+past|quarter\s+past|quarter\s+to)\s+'
  '($_hourToken)'
  r'\s*(am|pm|a\.m\.|p\.m\.)?\b',
  caseSensitive: false,
);

final RegExp _oclockPattern = RegExp(
  '\\b($_hourToken)'
  r"\s*o['’]?clock\b",
  caseSensitive: false,
);

final RegExp _namedClockPattern = RegExp(
  r'\b(?:at\s+)?(noon|midnight)\b',
  caseSensitive: false,
);

LocalTime? _clockFromParts({
  required int hour,
  required int minute,
  required String? ampm,
  required String? periodHint,
  bool morningContext = false,
}) {
  final String? marker = ampm?.toLowerCase().replaceAll('.', '');
  if (marker != null) {
    if (hour < 1 || hour > 12 || minute < 0 || minute > 59) {
      return null;
    }
    int h = hour % 12;
    if (marker == 'pm') {
      h += 12;
    }
    return LocalTime(h, minute);
  }
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return null;
  }
  if (periodHint == 'pm') {
    // "every night at 9" or "tonight at 9" means 9 pm.
    if (hour >= 1 && hour <= 11) {
      return LocalTime(hour + 12, minute);
    }
    if (hour == 12) {
      return LocalTime(12, minute);
    }
    return LocalTime(hour, minute);
  }
  if (periodHint == 'am') {
    if (hour == 12) {
      return LocalTime(0, minute);
    }
    if (hour >= 1 && hour <= 11) {
      return LocalTime(hour, minute);
    }
    return LocalTime(hour, minute);
  }
  // A bare hour: 1 to 6 means pm, 7 to 11 means am, 12 is noon. A routine
  // or wake-up word makes 4 to 11 morning ("wake up at 5:30 every day").
  if (morningContext && hour >= 4 && hour <= 11) {
    return LocalTime(hour, minute);
  }
  if (hour >= 1 && hour <= 6) {
    return LocalTime(hour + 12, minute);
  }
  if (hour >= 7 && hour <= 11) {
    return LocalTime(hour, minute);
  }
  if (hour == 12) {
    return LocalTime(12, minute);
  }
  return LocalTime(hour, minute);
}

_ClockMatch? _parseClock(String text, String? periodHint) {
  final bool morningContext = _isMorningContext(text);
  for (final RegExpMatch match in _colonClockPattern.allMatches(text)) {
    final int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    final String? ampm = match.group(3);
    final LocalTime? time = _clockFromParts(
      hour: hour,
      minute: minute,
      ampm: ampm,
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (time != null) {
      return _ClockMatch(time, AgentSpan(match.start, match.end));
    }
  }

  // Fraction phrases go before the plain am/pm clock: in "quarter past 9pm"
  // the "9pm" alone would otherwise win and leave "quarter past" in the title.
  for (final RegExpMatch match in _fractionClockPattern.allMatches(text)) {
    final String kind = match.group(1)!.toLowerCase();
    final int? hour =
        int.tryParse(match.group(2)!) ?? _wordNumber(match.group(2)!);
    if (hour == null) {
      continue;
    }
    final LocalTime? base = _clockFromParts(
      hour: hour,
      minute: 0,
      ampm: match.group(3),
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (base == null) {
      continue;
    }
    int minutes = base.minutesSinceMidnight;
    if (kind == 'half past') {
      minutes += 30;
    } else if (kind == 'quarter past') {
      minutes += 15;
    } else {
      minutes -= 15;
    }
    minutes = ((minutes % 1440) + 1440) % 1440;
    return _ClockMatch(
      LocalTime(minutes ~/ 60, minutes % 60),
      AgentSpan(match.start, match.end),
    );
  }

  for (final RegExpMatch match in _ampmClockPattern.allMatches(text)) {
    final int? hour =
        int.tryParse(match.group(1)!) ?? _wordNumber(match.group(1)!);
    if (hour == null) {
      continue;
    }
    final LocalTime? time = _clockFromParts(
      hour: hour,
      minute: 0,
      ampm: match.group(2),
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (time != null) {
      return _ClockMatch(time, AgentSpan(match.start, match.end));
    }
  }

  for (final RegExpMatch match in _bajePattern.allMatches(text)) {
    final int? hour =
        int.tryParse(match.group(1)!) ?? _wordNumber(match.group(1)!);
    if (hour == null) {
      continue;
    }
    final int minute = int.tryParse(match.group(2) ?? '0') ?? 0;
    final LocalTime? time = _clockFromParts(
      hour: hour,
      minute: minute,
      ampm: null,
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (time != null) {
      return _ClockMatch(time, AgentSpan(match.start, match.end));
    }
  }

  for (final RegExpMatch match in _namedClockPattern.allMatches(text)) {
    final String word = match.group(1)!.toLowerCase();
    return _ClockMatch(
      word == 'noon' ? const LocalTime(12, 0) : const LocalTime(0, 0),
      AgentSpan(match.start, match.end),
    );
  }

  for (final RegExpMatch match in _atHourPattern.allMatches(text)) {
    final int? hour =
        int.tryParse(match.group(1)!) ?? _wordNumber(match.group(1)!);
    if (hour == null) {
      continue;
    }
    final int? minute = match.group(2) == null
        ? null
        : int.tryParse(match.group(2)!);
    if (minute == null && match.group(2) != null) {
      continue;
    }
    final LocalTime? time = _clockFromParts(
      hour: hour,
      minute: minute ?? 0,
      ampm: null,
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (time != null) {
      return _ClockMatch(time, AgentSpan(match.start, match.end));
    }
  }

  for (final RegExpMatch match in _oclockPattern.allMatches(text)) {
    final int? hour =
        int.tryParse(match.group(1)!) ?? _wordNumber(match.group(1)!);
    if (hour == null) {
      continue;
    }
    final LocalTime? time = _clockFromParts(
      hour: hour,
      minute: 0,
      ampm: null,
      periodHint: periodHint,
      morningContext: morningContext,
    );
    if (time != null) {
      return _ClockMatch(time, AgentSpan(match.start, match.end));
    }
  }

  return null;
}

/// "in the morning", "in the afternoon", "in the evening", "at night" and
/// bare "morning/afternoon/evening/night" pick am/pm for a nearby bare hour
/// and give a default time when no hour is said. They never stay in a title.
final RegExp _dayPartPattern = RegExp(
  '\\b(?:(?:in\\s+(?:the\\s+)?|at\\s+)($partWordsSrc)|'
  '($partWordsSrc))\\b',
  caseSensitive: false,
);

/// Romanised Nepali "5 baje" (5 o'clock), "5 bajey", "5 baje ko".
final RegExp _bajePattern = RegExp(
  '\\b(?:at\\s+)?($_hourToken)(?::(\\d{2}))?\\s*(?:baje|bajey)'
  r'(?:\s+ko)?\b',
  caseSensitive: false,
);

class _DayPartMatch {
  const _DayPartMatch(this.span, this.periodHint, this.defaultTime);

  final AgentSpan span;
  final String periodHint;
  final LocalTime defaultTime;
}

_DayPartMatch? _parseDayPart(String text) {
  final RegExpMatch? match = _dayPartPattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  // A bare "night" right after "last" refers to the past, not a daypart.
  if (match.group(1) == null) {
    final String before = text.substring(0, match.start);
    if (RegExp(r'\blast\s+$', caseSensitive: false).hasMatch(before) ||
        RegExp(r'\b(?:every|each)\b', caseSensitive: false).hasMatch(before)) {
      // "every evening" belongs to the repeat phrase, which already picks
      // the part-of-day time; do not let it shadow that default.
      return null;
    }
  }
  final String word = (match.group(1) ?? match.group(2)!).toLowerCase();
  return switch (partKey(word)) {
    'morning' => _DayPartMatch(
      AgentSpan(match.start, match.end),
      'am',
      const LocalTime(8, 0),
    ),
    'afternoon' => _DayPartMatch(
      AgentSpan(match.start, match.end),
      'pm',
      const LocalTime(13, 0),
    ),
    'evening' => _DayPartMatch(
      AgentSpan(match.start, match.end),
      'pm',
      const LocalTime(18, 0),
    ),
    _ => _DayPartMatch(
      AgentSpan(match.start, match.end),
      'pm',
      const LocalTime(21, 0),
    ),
  };
}

/// "30 minutes before" / "2 hours before" sets how early the reminder rings.
class ParsedLead {
  const ParsedLead({required this.span, required this.minutes});

  final AgentSpan span;
  final int minutes;
}

final RegExp _leadBeforePattern = RegExp(
  r'\b(\d+|an?|one|two|too|three|four|(?<=\bme\s)for|five|six|seven|eight|'
  r'nine|ten|eleven|twelve|twenty|thirty|forty|fifty|sixty)\s+'
  r'(minutes?|mins?|hours?|hrs?|days?)\s+before\b',
  caseSensitive: false,
);

ParsedLead? parseLeadBefore(String text) {
  final RegExpMatch? match = _leadBeforePattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  final int? amount = _wordNumber(match.group(1)!);
  if (amount == null) {
    return null;
  }
  final String unit = match.group(2)!.toLowerCase();
  return ParsedLead(
    span: AgentSpan(match.start, match.end),
    minutes: unit.startsWith('d')
        ? amount * 1440
        : unit.startsWith('h')
        ? amount * 60
        : amount,
  );
}

ParsedWhen? parseWhen(
  String text,
  DateTime now, {
  String? periodHint,
  bool allowDayOnly = true,
  bool allowTimeOnly = true,
}) {
  final DateTime today = dateOnly(now);

  final RegExpMatch? relative = _relativePattern.firstMatch(text);
  if (relative != null) {
    final int? amount = _wordNumber(relative.group(1)!);
    if (amount != null) {
      final String unit = relative.group(2)!.toLowerCase();
      final AgentSpan span = AgentSpan(relative.start, relative.end);
      if (unit.startsWith('day') ||
          unit.startsWith('week') ||
          unit.startsWith('month')) {
        if (!allowDayOnly) {
          return null;
        }
        // "in a week" is 7 days; "in a month" is the same day next month.
        final DateTime dayTarget = unit.startsWith('week')
            ? addDays(today, amount * 7)
            : unit.startsWith('month')
            ? DateTime(today.year, today.month + amount, today.day)
            : addDays(today, amount);
        return ParsedWhen(
          day: dayTarget,
          time: null,
          hasDay: true,
          hasTime: false,
          explicitWeekday: false,
          spans: span,
          covered: <AgentSpan>[span],
        );
      }
      final int minutes = unit.startsWith('h') ? amount * 60 : amount;
      final DateTime target = now.add(Duration(minutes: minutes));
      if (!allowTimeOnly) {
        return null;
      }
      return ParsedWhen(
        day: dateOnly(target),
        time: LocalTime(target.hour, target.minute),
        hasDay: true,
        hasTime: true,
        explicitWeekday: false,
        spans: span,
        covered: <AgentSpan>[span],
        relative: true,
      );
    }
  }

  final DayMatch? dayMatch = allowDayOnly ? parseDay(text, now) : null;
  final _DayPartMatch? dayPart = allowTimeOnly ? _parseDayPart(text) : null;
  final String? hint =
      periodHint ?? dayMatch?.periodHint ?? dayPart?.periodHint;
  final _ClockMatch? clockMatch = allowTimeOnly
      ? _parseClock(text, hint)
      : null;

  if (dayMatch == null && clockMatch == null && dayPart == null) {
    return null;
  }

  DateTime date = dayMatch?.date ?? today;
  LocalTime? time =
      clockMatch?.time ?? dayMatch?.defaultTime ?? dayPart?.defaultTime;
  final bool hasTime = time != null;

  if (hasTime) {
    final LocalTime startTime = time;
    final DateTime candidate = combineDateAndTime(date, startTime);
    if (!candidate.isAfter(now)) {
      // A bare 7 to 11 with no am/pm said ("call dad at 7" at 4 pm) means
      // the evening reading today, when that is still ahead.
      final bool bareMorningHour =
          clockMatch != null &&
          hint == null &&
          (dayMatch == null ||
              (dayMatch.date == today && !dayMatch.explicitDate)) &&
          !_isMorningContext(text) &&
          ((dayMatch != null &&
                  dayMatch.date == today &&
                  !dayMatch.explicitDate) ||
              !RegExp(
                r'(?:a\.?m\.?|p\.?m\.?|baje)',
                caseSensitive: false,
              ).hasMatch(clockMatch.span.textIn(text)));
      final bool hasEveningReading =
          bareMorningHour && startTime.hour >= 7 && startTime.hour <= 11;
      if (hasEveningReading &&
          combineDateAndTime(
            today,
            LocalTime(startTime.hour + 12, startTime.minute),
          ).isAfter(now)) {
        time = LocalTime(startTime.hour + 12, startTime.minute);
        date = today;
      } else if (dayMatch != null && dayMatch.explicitDate) {
        // "on the 5th at 9" said after 9 on the 5th means next month.
        date = nextMonthSameDay(date);
      } else if (dayMatch != null && dayMatch.date.isBefore(today)) {
        // "yesterday at 5" stays yesterday even though the time is past.
      } else if (dayMatch != null && dayMatch.weekday && date == today) {
        date = addDays(date, 7);
      } else if (date == today) {
        date = addDays(date, 1);
      } else {
        // A date in the past should not happen, but guard against it.
        date = addDays(today, 1);
      }
    }
  }

  final List<AgentSpan> covered = <AgentSpan>[
    if (dayMatch != null) dayMatch.span,
    if (clockMatch != null) clockMatch.span,
    if (dayPart != null) dayPart.span,
  ];
  final int start = covered
      .map((AgentSpan span) => span.start)
      .reduce((int a, int b) => a < b ? a : b);
  final int end = covered
      .map((AgentSpan span) => span.end)
      .reduce((int a, int b) => a > b ? a : b);

  return ParsedWhen(
    day: date,
    time: time,
    hasDay: dayMatch != null,
    hasTime: hasTime,
    explicitWeekday: dayMatch?.weekday ?? false,
    spans: AgentSpan(start, end),
    covered: covered,
  );
}

final RegExp _morningWordPattern = RegExp(
  r'\b(?:wake|alarm|morning|breakfast|subah|bihana|bihaana|uthau|uthne|'
  r'uthna)\b',
  caseSensitive: false,
);

final RegExp _eveningWordPattern = RegExp(
  r'\b(?:evening|dinner|night|tonight|sanjha|ratri|raati|raat|beluka|'
  r'pm|p\.m\.|baje\s+pm)\b',
  caseSensitive: false,
);

/// A wake-up or routine sentence with no evening word: a bare 4 to 11 is
/// morning.
bool _isMorningContext(String text) =>
    _morningWordPattern.hasMatch(text) && !_eveningWordPattern.hasMatch(text);

/// The number a word or digits stand for ("two" is 2, "30" is 30). Null when
/// it is neither.
int? wordNumber(String raw) => _wordNumber(raw);

/// A clock time from an hour, a minute and an optional am/pm marker, read the
/// way a bare hour is read elsewhere: 1 to 6 is the afternoon, 7 to 11 the
/// morning, and 12 is noon. Null for an hour or minute that cannot exist.
LocalTime? clockTimeFrom(int hour, int minute, String? ampm) =>
    _clockFromParts(hour: hour, minute: minute, ampm: ampm, periodHint: null);
