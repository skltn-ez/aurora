/// Internal habit parsing ("read 10 pages every night", "log 8 glasses of
/// water") for the local agent.
library;

import 'package:aurora/data/habit_times.dart';

import 'food_parser.dart' show parseFoodLog;
import 'models.dart';
import 'money_parser.dart' show saidPrice;
import 'repeat_parser.dart';
import 'text_utils.dart';
import 'time_parser.dart';

/// True when the text is an explicit task/reminder command, which wins over
/// habit creation ("remind me to stretch every day" is a task, not a habit).
bool looksLikeTaskCommand(String text) {
  return RegExp(
    r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
    r'(?:remind\b|set\s+(?:a\s+|an\s+)?(?:reminders?|remainders?)\b|remember\s+to\b|'
    r'add\b.{0,40}\bto\s+my\s+(?:tasks?|reminders?|remainders?|to-?dos?|list)\b|'
    r'(?:add|create|make)\s+(?:(?:a|an|the|my)\s+)?(?:new\s+)?'
    r'(?:tasks?|reminders?|remainders?|to-?dos?)\s+'
    r'(?:(?:with\s+the\s+(?:name|title)|name\s+is|named|called|titled)\b)|'
    r'new\s+(?:task|reminder|to-?do)\b|(?:task|to-?do)\s*:)',
    caseSensitive: false,
  ).hasMatch(text.trim());
}

final RegExp _habitWordPattern = RegExp(
  r'\b(habits?|routines?|check-?ins?|track(?:ing)?)\b',
  caseSensitive: false,
);

/// A reminder gap said in one habit sentence ("every hour", "hourly").
class ParsedHabitInterval {
  const ParsedHabitInterval({required this.everyMinutes, required this.span});

  final int everyMinutes;
  final AgentSpan span;
}

/// The first and last minute a repeating habit may ring between.
class ParsedHabitRange {
  const ParsedHabitRange({
    required this.from,
    required this.until,
    required this.span,
  });

  final LocalTime from;
  final LocalTime until;
  final AgentSpan span;
}

const String _intervalNumber =
    r'(?:\d{1,4}|one|two|too|three|four|for|five|six|seven|eight|nine|ten|'
    r'eleven|twelve|twenty|thirty|forty|fifty|sixty)';

final RegExp _hourlyIntervalPattern = RegExp(
  r'\b(?:(?:every|each)\s+(?:one\s+)?hour|hourly)\b',
  caseSensitive: false,
);

final RegExp _intervalPattern = RegExp(
  '\\b(?:every|each)\\s+(?:half[\\s-]+(?:an?[\\s-]+)?hours?|'
  '($_intervalNumber)\\s*(hours?|hrs?|minutes?|mins?))\\b',
  caseSensitive: false,
);

ParsedHabitInterval? parseHabitInterval(String text) {
  final RegExpMatch? hourly = _hourlyIntervalPattern.firstMatch(text);
  if (hourly != null) {
    return ParsedHabitInterval(
      everyMinutes: 60.clamp(minHabitEveryMinutes, maxHabitEveryMinutes),
      span: AgentSpan(hourly.start, hourly.end),
    );
  }
  final RegExpMatch? match = _intervalPattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  final String? raw = match.group(1);
  final int minutes;
  if (raw == null) {
    minutes = 30;
  } else {
    final int? amount = wordNumber(raw);
    if (amount == null || amount <= 0) {
      return null;
    }
    final String unit = match.group(2)!.toLowerCase();
    minutes = unit.startsWith('h') ? amount * 60 : amount;
  }
  // "every 24 hours" is once a day, not a gap inside the day.
  if (minutes > maxHabitEveryMinutes) {
    return null;
  }
  return ParsedHabitInterval(
    everyMinutes: minutes.clamp(minHabitEveryMinutes, maxHabitEveryMinutes),
    span: AgentSpan(match.start, match.end),
  );
}

const String _rangeHour =
    r'(?:\d{1,2}|one|two|too|three|four|for|five|six|seven|eight|nine|ten|'
    r'eleven|twelve)';

final RegExp _rangePattern = RegExp(
  '\\b(?:from|between)\\s+($_rangeHour)(?::(\\d{2}))?\\s*'
  r'(am|pm|a\.?m\.?|p\.?m\.?)?\s*(?:to|until|till|and)\s+'
  '($_rangeHour)(?::(\\d{2}))?'
  r'(?:\s*(am|pm|a\.?m\.?|p\.?m\.?))?(?![\w:])',
  caseSensitive: false,
);

/// Only one end said: "from 9 am", "starting at 9", "until 6 pm".
final RegExp _oneEndPattern = RegExp(
  r'\b(from|starting(?:\s+(?:at|from))?|until|till)\s+'
  '($_rangeHour)(?::(\\d{2}))?'
  r'(?:\s*(am|pm|a\.?m\.?|p\.?m\.?))?(?![\w:])',
  caseSensitive: false,
);

int? _parseRangeHour(String raw) => int.tryParse(raw) ?? wordNumber(raw);

String? _normalizeMeridiem(String? raw) {
  if (raw == null || raw.isEmpty) {
    return null;
  }
  return raw.toLowerCase().replaceAll('.', '');
}

ParsedHabitRange? parseHabitRange(String text) {
  final RegExpMatch? match = _rangePattern.firstMatch(text);
  if (match == null) {
    return _parseOneEnd(text);
  }
  final int? hour = _parseRangeHour(match.group(1)!);
  final int? untilHour = _parseRangeHour(match.group(4)!);
  if (hour == null || untilHour == null) {
    return null;
  }
  final int minute = int.tryParse(match.group(2) ?? '0') ?? 0;
  final int untilMinute = int.tryParse(match.group(5) ?? '0') ?? 0;
  final LocalTime? from = clockTimeFrom(
    hour,
    minute,
    _normalizeMeridiem(match.group(3)),
  );
  final LocalTime? until = clockTimeFrom(
    untilHour,
    untilMinute,
    _normalizeMeridiem(match.group(6)),
  );
  if (from == null || until == null) {
    return null;
  }
  return ParsedHabitRange(
    from: from,
    until: until,
    span: AgentSpan(match.start, match.end),
  );
}

ParsedHabitRange? _parseOneEnd(String text) {
  final RegExpMatch? match = _oneEndPattern.firstMatch(text);
  final int? hour = match == null ? null : _parseRangeHour(match.group(2)!);
  if (match == null || hour == null) {
    return null;
  }
  final LocalTime? said = clockTimeFrom(
    hour,
    int.tryParse(match.group(3) ?? '0') ?? 0,
    _normalizeMeridiem(match.group(4)),
  );
  if (said == null) {
    return null;
  }
  final bool isEnd =
      match.group(1)!.toLowerCase().endsWith('til') ||
      match.group(1)!.toLowerCase() == 'till';
  return ParsedHabitRange(
    from: isEnd
        ? const LocalTime(
            defaultHabitFromMinutes ~/ 60,
            defaultHabitFromMinutes % 60,
          )
        : said,
    until: isEnd
        ? said
        : const LocalTime(
            defaultHabitUntilMinutes ~/ 60,
            defaultHabitUntilMinutes % 60,
          ),
    span: AgentSpan(match.start, match.end),
  );
}

bool _overlaps(AgentSpan a, AgentSpan b) => a.start < b.end && b.start < a.end;

final RegExp _goalUnitPattern = RegExp(
  r'(\d[\d,]*(?:\.\d+)?)\s*'
  r'(pages?|glasses?|cups?|steps?|minutes?|mins?|hours?|hrs?|km|'
  r'kilometres?|kilometers?|metres?|meters?|litres?|liters?|times?|'
  r'workouts?|pushups?|situps?|books?|chapters?|miles?|sessions?|sets?|reps?)'
  r'\b(?:\s+of)?',
  caseSensitive: false,
);

/// Removes leading filler ("i want to", "add a habit of", ...) by extending
/// [ranges]; returns the remaining blanked text.
String _stripHabitPrefixes(String text, List<AgentSpan> ranges) {
  final RegExp leading = RegExp(
    r'^\s*(?:(?:please|hey|hi|hello|ok(?:ay)?|aurora|so|um|just|really|'
    r'actually)[,\s!]+)*'
    r"(?:(?:(?:i|we|you|he|she|they)\s+)?"
    r"(?:want|wanna|would\s+like|'?d\s+like|need|have\s+to)"
    r"\s+(?:to\s+)?|let'?s\s+|help\s+me\s+)?"
    r'(?:(?:add|create|make|track|start|build|new|set\s+up)\s+)?'
    r'\s*(?:(?:a|an|my|the)\s+)?'
    r'(?:(?:habit|routine|check-?in)s?\s*[:,]?\s*(?:of|to|for)?\s*|'
    r'(?:habit|routine)s?\s+(?:of|to|for)\s*)?',
    caseSensitive: false,
  );
  final RegExp remind = RegExp(
    r'^\s*(?:remind(?:er)?\s+(?:me\s+)?(?:to|about)\s+|'
    r'rem(?:i|e|a)?nd\s+me\s+(?:(?:to|about)\s+)?)',
    caseSensitive: false,
  );
  for (int i = 0; i < 8; i++) {
    final String blanked = blankRanges(text, ranges);
    final RegExpMatch? match = leading.firstMatch(blanked);
    if (match != null &&
        match.end > match.start &&
        blanked.substring(match.start, match.end).trim().isNotEmpty) {
      ranges.add(AgentSpan(match.start, match.end));
      continue;
    }
    final RegExpMatch? remindMatch = remind.firstMatch(blanked);
    if (remindMatch != null && remindMatch.end > remindMatch.start) {
      ranges.add(AgentSpan(remindMatch.start, remindMatch.end));
      continue;
    }
    break;
  }
  return blankRanges(text, ranges);
}

LocalAgentResult? parseHabitCreate(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }
  final ParsedHabitInterval? interval = parseHabitInterval(trimmed);
  if (looksLikeTaskCommand(trimmed) && interval == null) {
    return null;
  }

  final ParsedRepeat? repeat = parseRepeat(trimmed);
  final bool habitWord = _habitWordPattern.hasMatch(trimmed);
  if (repeat == null && !habitWord && interval == null) {
    return null;
  }

  final List<AgentSpan> ranges = <AgentSpan>[
    if (repeat != null) repeat.span,
    if (interval != null) interval.span,
  ];
  final ParsedHabitRange? range = interval == null
      ? null
      : parseHabitRange(trimmed);
  if (range != null) {
    ranges.add(range.span);
  }

  final RegExpMatch? candidate = _goalUnitPattern.firstMatch(trimmed);
  final RegExpMatch? goalMatch =
      candidate != null &&
          !ranges.any(
            (AgentSpan span) =>
                _overlaps(AgentSpan(candidate.start, candidate.end), span),
          )
      ? candidate
      : null;
  double? goal;
  String unit = '';
  if (goalMatch != null) {
    goal = double.tryParse(goalMatch.group(1)!.replaceAll(',', ''));
    unit = goalMatch.group(2)!.toLowerCase();
    ranges.add(AgentSpan(goalMatch.start, goalMatch.end));
  }

  final ParsedWhen? when = parseWhen(
    blankRanges(trimmed, ranges),
    now,
    periodHint: repeat?.periodHint,
    allowDayOnly: false,
  );
  if (when != null) {
    ranges.addAll(when.covered);
  }

  String blanked = _stripHabitPrefixes(trimmed, ranges);
  // "track my water intake" has no "habit of ..." structure; drop the
  // tracking verb and possessive so the name is just the activity.
  final RegExp trackPrefix = RegExp(
    r'^\s*(?:track|tracking|log|record|monitor|count|measure)\s+'
    r'(?:my\s+|the\s+|a\s+|an\s+)?',
    caseSensitive: false,
  );
  for (int i = 0; i < 3; i++) {
    final RegExpMatch? match = trackPrefix.firstMatch(blanked);
    if (match == null || match.end <= match.start) {
      break;
    }
    ranges.add(AgentSpan(match.start, match.end));
    blanked = blankRanges(trimmed, ranges);
  }
  stripNameSyntax(
    trimmed,
    ranges,
    hasWhen: repeat != null || when != null || interval != null,
  );
  blanked = blankRanges(trimmed, ranges);
  String name = collapseWhitespace(blanked);
  name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  name = name.replaceAll(RegExp(r'[.!?,;:]+$'), '').trim();
  // A trailing "for"/"every"/"please" leftover belongs to the repeat phrase
  // or is voice filler.
  name = name.replaceAll(
    RegExp(
      r'\s+(?:for|every|please|just|really|actually)\s*$',
      caseSensitive: false,
    ),
    '',
  );
  if (name.isEmpty ||
      RegExp(
        r'\b(?:is|are|was|were|has|have|had)\b',
        caseSensitive: false,
      ).hasMatch(name)) {
    return null;
  }

  final HabitKind kind;
  final double habitGoal;
  final String habitUnit;
  if (unit.startsWith('step')) {
    kind = HabitKind.steps;
    habitGoal = goal ?? 0;
    habitUnit = 'steps';
  } else if (goal != null && goal > 0) {
    kind = HabitKind.count;
    habitGoal = goal;
    habitUnit = unit;
  } else {
    kind = HabitKind.check;
    habitGoal = 1;
    habitUnit = '';
  }

  final AgentSpan? titleSpan = nonBlankSpan(blanked);
  final LocalTime? time;
  final int? everyMinutes;
  final int? untilMinutes;
  if (interval != null) {
    everyMinutes = interval.everyMinutes;
    if (range != null) {
      time = range.from;
      untilMinutes = range.until.minutesSinceMidnight;
    } else {
      time = const LocalTime(
        defaultHabitFromMinutes ~/ 60,
        defaultHabitFromMinutes % 60,
      );
      untilMinutes = defaultHabitUntilMinutes;
    }
  } else {
    everyMinutes = null;
    untilMinutes = null;
    time = when?.time ?? repeat?.defaultTime;
  }
  return AddHabit(
    name: capitalizeFirst(name),
    kind: kind,
    goal: habitGoal,
    unit: habitUnit,
    repeat: repeat?.repeat ?? const TaskRepeat.daily(),
    time: time,
    everyMinutes: everyMinutes,
    untilMinutes: untilMinutes,
    spans: AgentSpans(
      title: titleSpan,
      time: when?.spans ?? range?.span ?? interval?.span ?? repeat?.span,
    ),
  );
}

final RegExp _logVerbPattern = RegExp(
  r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+|so\s+)*'
  r'(?:i\s+)?(log|record|count|did|walked|ran|jogged|cycled|swam|'
  r'drink|drank|drinking|drinks|piyo|piye|eat|ate|eaten|eating|eats|had|'
  r'having)\s+'
  r'(?:that\s+|my\s+|the\s+)?(.+?)\s*[.!]*$',
  caseSensitive: false,
);

/// Verbs that log consumption; they only produce a [LogHabit] when the text
/// names a habit the user already has (otherwise "i drank coffee" is a meal).
const Set<String> _consumptionVerbs = <String>{
  'piyo',
  'piye',
  'drink',
  'drank',
  'drinking',
  'drinks',
  'eat',
  'ate',
  'eaten',
  'eating',
  'eats',
  'had',
  'having',
};

/// Verbs for drinking: "drank 2 glasses" logs water when no other drink is
/// named.
const Set<String> _drinkVerbs = <String>{
  'drink',
  'drank',
  'drinking',
  'drinks',
  'piyo',
  'piye',
};

/// True when [remainder] (the text after the amount) is only water, or a
/// glass, cup or litre with no other drink named: "2 glasses", "a glass of
/// water", "2 gilas paani".
bool _isWaterServing(String remainder, String? unit) {
  final String low = remainder
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^(?:a|an|one)\s+'), '')
      .replaceFirst(
        RegExp(r'^(?:glass|cup|bottle|litre|liter)(?:es|s)?\s*'),
        '',
      )
      .replaceFirst(RegExp(r'^of\s+'), '')
      .trim();
  final bool isWater =
      low.isEmpty || low == 'water' || low == 'paani' || low == 'pani';
  final bool namesServing =
      (unit != null &&
          RegExp(r'glass|gilas|cup|bottle|litre|liter|^l$').hasMatch(unit)) ||
      RegExp(r'glass|cup|bottle|litre|water|paani|pani|gilas')
          .hasMatch(remainder.toLowerCase());
  return isWater && namesServing;
}

String _stemWord(String word) {
  return switch (word) {
    'drank' || 'drunk' || 'drinking' || 'drinks' => 'drink',
    'ate' || 'eaten' || 'eating' || 'eats' || 'had' || 'having' => 'eat',
    'ran' => 'run',
    'swam' => 'swim',
    'walked' => 'walk',
    'jogged' => 'jog',
    'cycled' => 'cycle',
    _ => word,
  };
}

List<String> _stemmedWords(String text) {
  return text
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((String w) => w.isNotEmpty)
      .map(_stemWord)
      .toList();
}

/// True when every word of [habitName] appears in [text], in order, after
/// stemming common verb forms: "i drank 2 glasses of water" matches the
/// habit "Drink water".
bool habitNameInText(String text, String habitName) {
  final String name = habitName.trim();
  if (name.isEmpty) {
    return false;
  }
  if (RegExp(
    '\\b${_escapeRegExp(name)}\\b',
    caseSensitive: false,
  ).hasMatch(text)) {
    return true;
  }
  final List<String> haystack = _stemmedWords(text);
  final List<String> needle = _stemmedWords(name);
  if (needle.isEmpty) {
    return false;
  }
  var i = 0;
  for (final String word in haystack) {
    if (word == needle[i]) {
      i++;
      if (i == needle.length) {
        return true;
      }
    }
  }
  return false;
}

final RegExp _amountUnitPattern = RegExp(
  r'(\d[\d,]*(?:\.\d+)?)\s*'
  r'(steps?|pages?|glasses?|gilas|cups?|minutes?|mins?|km|kilometres?|'
  r'kilometers?|metres?|meters?|litres?|liters?|times?|workouts?|pushups?|'
  r'situps?|books?|chapters?|miles?|sessions?|sets?|reps?)\b',
  caseSensitive: false,
);

const Map<String, String> _verbHabitNames = <String, String>{
  'walked': 'walk',
  'ran': 'run',
  'jogged': 'jog',
  'cycled': 'cycle',
  'swam': 'swim',
};

String _escapeRegExp(String value) {
  return value.replaceAll(RegExp(r'[.*+?^${}()|[\]\\]'), r'\$&');
}

LocalAgentResult? parseHabitLog(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }

  // A sentence with a gap between reminders ("hourly", "every 2 hours"), a
  // repeat ("every day", "daily") or the word "habit" makes a habit, not a
  // one-off log: "drink 8 glasses of water daily" is the habit. Past-tense
  // logs ("i drank water every day") stay logs.
  final RegExpMatch? logMatch = _logVerbPattern.firstMatch(trimmed);
  final bool pastLog =
      logMatch != null &&
      const {
        'drank',
        'ate',
        'eaten',
        'had',
        'walked',
        'ran',
        'jogged',
        'cycled',
        'swam',
      }.contains(logMatch.group(1)!.toLowerCase());
  // "log my habit water" ticks off a habit that is already there.
  final bool askedToLog =
      logMatch != null &&
      const {
        'log',
        'record',
        'count',
        'did',
      }.contains(logMatch.group(1)!.toLowerCase());
  if (!pastLog &&
      (parseHabitInterval(trimmed) != null ||
          parseRepeat(trimmed) != null ||
          (!askedToLog && _habitWordPattern.hasMatch(trimmed)))) {
    final LocalAgentResult? created = parseHabitCreate(trimmed, now, context);
    if (created != null) {
      return created;
    }
  }

  final RegExpMatch? match = _logVerbPattern.firstMatch(trimmed);
  if (match == null) {
    return null;
  }
  final String verb = match.group(1)!.toLowerCase();
  final String rest = match.group(2)!;
  if (rest.isEmpty) {
    return null;
  }

  double amount = 1;
  String remainder = rest;
  String? unitText;
  AgentSpan? amountSpan;
  AgentSpan? titleSpan;

  final RegExpMatch? qty = _amountUnitPattern.firstMatch(rest);
  if (qty != null) {
    amount = double.tryParse(qty.group(1)!.replaceAll(',', '')) ?? amount;
    unitText = qty.group(2)!.toLowerCase();
    remainder = '${rest.substring(0, qty.start)} ${rest.substring(qty.end)}'
        .trim();
    // Locate the quantity inside the original text for the span.
    final int qtyAt = trimmed.indexOf(qty.group(0)!, match.start);
    if (qtyAt >= 0) {
      amountSpan = AgentSpan(qtyAt, qtyAt + qty.group(0)!.length);
    }
  }

  // Prefer a habit the user already has.
  final bool consumption = _consumptionVerbs.contains(verb);
  String? habit;
  for (final String known in context.habitNames) {
    if (habitNameInText(trimmed, known)) {
      habit = known.trim();
      if (titleSpan == null) {
        final RegExpMatch? found = RegExp(
          '\\b${_escapeRegExp(habit.split(' ').last)}\\b',
          caseSensitive: false,
        ).firstMatch(trimmed);
        if (found != null) {
          titleSpan = AgentSpan(found.start, found.end);
        }
      }
      break;
    }
  }

  if (habit == null &&
      _drinkVerbs.contains(verb) &&
      _isWaterServing(remainder, unitText)) {
    // "drank 2 glasses", "drank a glass of water", "piyo 2 gilas paani":
    // water, not a meal.
    habit = 'Water';
  }

  if (habit == null) {
    if (consumption) {
      // "i drank coffee" is a meal, not a habit log, unless a known habit
      // matched above.
      return null;
    }
    // "log a Lays chips, it was Rs 50" is food, not a habit's name.
    if (verb == 'log' || verb == 'record') {
      final LocalAgentResult? food = parseFoodLog(trimmed, rest, now, context);
      if (food != null) return food;
      if (saidPrice(rest) != null) {
        return const NotUnderstood(
          asks: true,
          suggestion:
              'Is that something you ate or something you bought? Say '
              '"I had ..." or "spent 50 on ...".',
        );
      }
    }
    final String cleaned = remainder
        .replaceAll(
          RegExp(r'^(?:of|for|to|in|on|about)\s+', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[.!?,;:]+$'), '')
        .trim();
    const Set<String> nonNames = <String>{
      'in',
      'on',
      'at',
      'to',
      'for',
      'of',
      'my',
      'the',
      'a',
      'an',
      'it',
      'today',
      'yesterday',
      'tonight',
      'tomorrow',
    };
    if (cleaned.isNotEmpty &&
        !nonNames.contains(cleaned.toLowerCase()) &&
        RegExp(r'[a-zA-Z]').hasMatch(cleaned)) {
      habit = capitalizeFirst(cleaned);
    } else {
      // "log 5000 steps" names the habit after its unit.
      habit =
          _verbHabitNames[verb] ??
          (unitText == null ? null : capitalizeFirst(unitText));
    }
    if (habit == null || habit.isEmpty) {
      return null;
    }
  }

  return LogHabit(
    habit: habit,
    amount: amount,
    spans: AgentSpans(title: titleSpan, amount: amountSpan),
  );
}
