/// View model for one habit: the values the design shows, derived from the
/// habit, its routine steps, today's entry and its progress.
library;

import '../../data/data.dart';

/// Amount per tap and the goal the form starts on, for each count unit.
/// Mirrors the design's `UNITS` table.
const Map<String, List<int>> habitUnits = <String, List<int>>{
  'glasses': <int>[1, 8],
  'pages': <int>[5, 10],
  'minutes': <int>[5, 20],
  'steps': <int>[500, 8000],
};

const List<String> _weekLetters = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const List<String> _weekNames = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "Every hour", "Every 45 min": the gap alone, capitalised for a card line.
String habitEveryTitle(int minutes) {
  final String text = habitEveryText(minutes);
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}

/// "1 hour", "45 min": the gap for a control already labelled "Every".
String habitGapText(int minutes) => minutes == 60
    ? '1 hour'
    : habitEveryText(minutes).replaceFirst('every ', '');

/// `1,234` style grouping, as the design writes amounts.
String habitAmount(int n) {
  final String digits = n.abs().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return n < 0 ? '-$out' : out.toString();
}

/// Words for a set of ISO weekdays (0 = Monday).
String habitDaysText(Set<int> days) {
  final List<int> sorted = days.toList()..sort();
  if (sorted.length == 7) return 'Every day';
  final String key = sorted.join(',');
  if (key == '0,1,2,3,4') return 'Weekdays';
  if (key == '5,6') return 'Weekends';
  return sorted.map((int i) => _weekNames[i].substring(0, 3)).join(', ');
}

/// Word for a weekday in a sentence, such as "Monday".
String habitWeekdayName(int index) => _weekNames[index];

/// Weekday letters, Monday first, as the grids label them.
List<String> get habitWeekLetters => _weekLetters;

/// Parse a comma list of step positions.
Set<int> parseDoneSteps(String? csv) => csv == null || csv.isEmpty
    ? <int>{}
    : csv.split(',').where((String s) => s.isNotEmpty).map(int.parse).toSet();

/// One cell of the 7-day strip or the 28-day grid.
class HabitDayView {
  const HabitDayView({
    required this.day,
    required this.weekday,
    required this.future,
    required this.planned,
    required this.done,
    required this.today,
  });

  final String day;

  /// ISO weekday, 0 = Monday.
  final int weekday;
  final bool future;
  final bool planned;
  final bool done;
  final bool today;

  /// Filled green when done (design: `bg`).
  bool get filled => done;

  /// Text is muted for future and unplanned days (design: `ink`).
  bool get muted => future || !planned;

  /// Ring: today gets an ink ring, past planned misses a hairline ring
  /// (design: `ring`). Done, unplanned and future cells have none.
  HabitRing get ring {
    if (done || !planned || future) return HabitRing.none;
    return today ? HabitRing.today : HabitRing.missed;
  }
}

enum HabitRing { none, today, missed }

/// Everything the habit screens need for one habit.
class HabitVm {
  const HabitVm({
    required this.habit,
    required this.steps,
    required this.entry,
    required this.progress,
    required this.today,
  });

  final Habit habit;
  final List<HabitStep> steps;

  /// Today's entry, if anything was written today.
  final HabitEntry? entry;
  final HabitProgress progress;

  /// `yyyy-MM-dd` for today in the app clock's zone.
  final String today;

  String get id => habit.id;
  String get name => habit.name;
  String get kind => habit.kind;
  bool get isCount => kind == 'count';
  bool get isSteps => kind == 'steps';
  bool get isCheck => kind == 'check';

  /// A count habit whose goal is the most a day may have.
  bool get isLimit => HabitRepository.isLimit(habit);

  /// Today's amount above a limit habit's goal, 0 when within it.
  int get overBy => isLimit && amount > goal ? amount - goal : 0;

  /// True when a limit habit's amount is above its goal today.
  bool get overLimit => overBy > 0;

  /// The "Why or how" note, or null when there is none.
  String? get note => habit.note.isEmpty ? null : habit.note;

  /// Counted by the phone's step counter (design `isAuto`): a count habit
  /// measured in steps that the phone fills. Taps must never overwrite its
  /// entries, so it always opens the sheet instead.
  bool get isAuto => isCount && habit.unit == 'steps' && habit.auto;

  /// Routine habits and phone-counted habits open their sheet on tap; plain
  /// count habits open it once today's goal is met.
  bool get sheetFirst => isSteps || isAuto;

  /// The quick tap opens the sheet instead of changing the entry: routines
  /// and auto habits always, count habits once today's goal is met (design
  /// rule).
  bool get opensSheet => sheetFirst || (isCount && full);

  Set<int> get weekdays => parseWeekdays(habit.weekdays);
  bool get plannedToday => weekdays.contains(weekdayOf(today));

  int get goal => habit.goal ?? 0;
  String get unit => habit.unit ?? '';
  int get stepCount => steps.length;
  Set<int> get doneSteps => parseDoneSteps(entry?.doneSteps);

  /// Amount added or removed by one tap or one press of +/-.
  int get stepSize => habitUnits[habit.unit]?.first ?? 1;

  /// Count amount, 0 for other kinds.
  int get amount => isCount ? (entry?.value ?? 0) : 0;

  /// 0..1 share of today's goal.
  double get share => HabitRepository.share(habit, steps.length, entry);
  bool get full => HabitRepository.isDone(habit, steps.length, entry);

  String? get timeText => habitReminderText(
    habit.reminderMinutes,
    habit.reminderEveryMinutes,
    habit.reminderUntilMinutes,
  );

  /// Tight lines show only the gap for a repeating reminder.
  String? get _shortTimeText {
    final repeat = cleanHabitRepeat(
      habit.reminderMinutes,
      habit.reminderEveryMinutes,
      habit.reminderUntilMinutes,
    );
    return repeat == null ? timeText : habitEveryTitle(repeat.every);
  }

  /// Value line on the list and in the sheet, e.g. "5 / 8 glasses". A limit
  /// habit reads "1 of at most 2 cups", or "4 cups, 2 over your limit".
  String get valueText {
    if (isCount) {
      if (isLimit) {
        final String unitText = unit.isEmpty ? '' : ' $unit';
        return overLimit
            ? '${habitAmount(amount)}$unitText, ${habitAmount(overBy)} '
                  'over your limit'
            : '${habitAmount(amount)} of at most '
                  '${habitAmount(goal)}$unitText';
      }
      return '${habitAmount(amount)} / ${habitAmount(goal)} $unit';
    }
    if (isSteps) return '${doneSteps.length} of $stepCount done';
    return full ? 'Done' : (_shortTimeText ?? 'Not yet');
  }

  /// Short value for the side-by-side tiles. A step counter shows just the
  /// amount, as the design does for auto habits. A limit habit never says
  /// "Done".
  String get shortText {
    if (full) return 'Done';
    if (isCount) {
      if (isLimit) {
        return overLimit
            ? '${habitAmount(amount)}, ${habitAmount(overBy)} over'
            : '${habitAmount(amount)} of at most ${habitAmount(goal)}';
      }
      return isAuto ? habitAmount(amount) : '$amount / $goal';
    }
    if (isSteps) return '${doneSteps.length} / $stepCount';
    return _shortTimeText ?? 'Tap';
  }

  /// "8 glasses, every day, 7:00 am" style plan line.
  String get planText {
    final String days = habitDaysText(weekdays);
    final String head = isCount
        ? isLimit
              ? 'At most ${habitAmount(goal)} $unit, ${days.toLowerCase()}'
              : '${habitAmount(goal)} $unit, ${days.toLowerCase()}'
        : days;
    return timeText == null ? head : '$head, $timeText';
  }

  int get streak => progress.streak;

  String get streakText => streak > 1
      ? '$streak in a row'
      : streak == 1
      ? '1 day so far'
      : 'Start today';

  /// The seven cells of the current week, Monday first.
  List<HabitDayView> get weekCells {
    final int todayWd = weekdayOf(today);
    return <HabitDayView>[
      for (int wd = 0; wd < 7; wd++)
        _cellFor(addDays(today, wd - todayWd), progress),
    ];
  }

  /// Four Monday-aligned weeks ending with the current one, oldest first.
  List<HabitDayView> get gridCells {
    final int todayWd = weekdayOf(today);
    final String start = addDays(today, -todayWd - 21);
    return <HabitDayView>[
      for (int i = 0; i < 28; i++) _cellFor(addDays(start, i), progress),
    ];
  }

  HabitDayView _cellFor(String day, HabitProgress p) {
    final bool future = daysBetween(today, day) > 0;
    final int wd = weekdayOf(day);
    HabitDayCell? hit;
    for (final HabitDayCell c in p.grid) {
      if (c.day == day) {
        hit = c;
        break;
      }
    }
    return HabitDayView(
      day: day,
      weekday: wd,
      future: future,
      planned: weekdays.contains(wd),
      done: !future && (hit?.done ?? false),
      today: day == today,
    );
  }
}
