/// Questions answered in plain sentences from the database. Every answer
/// reads the clock on the day it is asked, so it is right at midnight and at
/// the end of a month.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/past_days.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

class Answers {
  Answers({
    required this.db,
    required this.ctx,
    required this.tasks,
    required this.food,
    required this.money,
    required this.calendar,
    required this.settings,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;
  final FoodRepository food;
  final MoneyRepository money;
  final CalendarRepository calendar;
  final SettingsRepository settings;

  late final WishRepository _wishes = WishRepository(db, ctx, settings);
  late final PastDays _past = PastDays(
    db: db,
    ctx: ctx,
    tasks: tasks,
    money: money,
  );

  Future<String> answer(QuestionKind kind) => switch (kind) {
    QuestionKind.whatsNext => _whatsNext(),
    QuestionKind.tomorrow => _tomorrow(),
    QuestionKind.today => _today(),
    QuestionKind.yesterday => _yesterday(),
    QuestionKind.consistency => _consistency(),
    QuestionKind.foodLeft => _foodLeft(),
    QuestionKind.budgetLeft => _budgetLeft(),
    QuestionKind.weekSummary => _week(),
    QuestionKind.billsDue => _billsDue(),
  };

  /// Every unpaid bill, the earliest first, one line each.
  Future<String> _billsDue() async {
    final bills = await money.watchBills(unsettledOnly: true).first;
    if (bills.isEmpty) return 'No bills are due.';
    final today = ctx.today();
    final lines = <String>[];
    for (final bill in bills.take(8)) {
      final when = bill.dueDay.compareTo(today) < 0
          ? 'late, it was due ${_dayHeading(bill.dueDay)}'
          : bill.dueDay == today
          ? 'today'
          : bill.dueDay == addDays(today, 1)
          ? 'tomorrow'
          : _dayHeading(bill.dueDay);
      final cash = await money.cash(bill.amountMinor);
      lines.add('- **${bill.title}**: $cash, $when');
    }
    if (bills.length > 8) lines.add('- And ${bills.length - 8} more in Money');
    return 'Bills to pay:\n${lines.join('\n')}';
  }

  Future<String> _tomorrow() async {
    final today = ctx.today();
    final tomorrow = addDays(today, 1);
    // Early in the morning "tomorrow" often means the day that has just
    // begun, so answer both days in that window.
    if (ctx.now().hour < 4) {
      final first = await _dayLine('Today', today);
      final second = await _dayLine('Tomorrow', tomorrow);
      return '$first\n$second';
    }
    return _dayLine('Tomorrow', tomorrow);
  }

  Future<String> _dayLine(String label, String day) async {
    final heading = _dayHeading(day);
    final grouped = <String, _DayItem>{};
    void add(int? at, String title) {
      final shown = title.trim();
      if (shown.isEmpty) return;
      final key = shown.toLowerCase();
      final item = grouped.putIfAbsent(key, () => _DayItem(shown));
      if (at != null) item.times.add(at);
    }

    for (final o in await tasks.occurrencesBetween(day, day)) {
      if (o.done) continue;
      add(o.timeMinutes, o.task.title);
    }
    final events = calendar.mergedItemsOf(
      await calendar.watchRange(day, day).first,
    );
    for (final e in events) {
      add(e.allDay ? null : e.startMinutes, e.title);
    }
    if (grouped.isEmpty) {
      return 'Nothing is planned for ${label.toLowerCase()}, $heading.';
    }
    final items = grouped.values.toList()
      ..sort((a, b) {
        final at = a.firstTime;
        final bt = b.firstTime;
        if (at == null && bt == null) {
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        }
        if (at == null) return 1;
        if (bt == null) return -1;
        final byTime = at.compareTo(bt);
        return byTime != 0
            ? byTime
            : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    final shown = items.take(6).toList();
    final more = items.length - shown.length;
    final texts = shown.map(_itemText).toList();
    // Several times on one item read as a list of times, so the items
    // themselves need a stronger separator than a comma.
    final severalTimes = shown.any((item) => item.times.length > 1);
    String body;
    if (more > 0) {
      body = '${texts.join(severalTimes ? '; ' : ', ')} and $more more';
    } else if (texts.length == 1) {
      body = texts.single;
    } else if (severalTimes) {
      body = texts.join('; ');
    } else {
      body = '${texts.take(texts.length - 1).join(', ')} and ${texts.last}';
    }
    return '$label, $heading: $body.';
  }

  String _itemText(_DayItem item) {
    if (item.times.isEmpty) return item.title;
    final times = item.times.toList()..sort();
    final shown = times.map(clockText).toList();
    final list = shown.length == 1
        ? shown.single
        : '${shown.take(shown.length - 1).join(', ')} and ${shown.last}';
    return '${item.title} at $list';
  }

  String _dayHeading(String day) {
    final p = parseDay(day);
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
    return '${weekdayName(day)} ${p.day} ${months[p.month - 1]}';
  }

  Future<String> _whatsNext() async {
    final today = ctx.today();
    final now = minuteNow(ctx);
    final timed = <(int, String)>[];
    for (final o in await tasks.occurrencesBetween(today, today)) {
      final at = o.task.timeMinutes;
      if (!o.done && at != null && at >= now) timed.add((at, o.task.title));
    }
    // Same rule as the What's next page: an event is listed until it ends,
    // and copies of one event are listed once.
    final events = calendar.mergedItemsOf(
      await calendar.watchRange(today, today).first,
    );
    for (final e in events) {
      final at = e.startMinutes;
      if (e.allDay || at == null) continue;
      if (eventIsOver(
        eventSpanOfItem(e),
        now: ctx.now(),
        zones: ctx.zones,
        defaultZone: ctx.zoneName,
      )) {
        continue;
      }
      timed.add((at, e.title));
    }
    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.$1.compareTo(b.$1));
      final (at, title) = timed.first;
      return 'Next: $title at ${clockText(at)}.';
    }
    final open = await tasks.occurrencesBetween(today, today);
    final ahead = await _nextTimedAhead(today);
    if (ahead != null) return ahead;
    return open.any((o) => !o.done)
        ? 'Nothing else is timed for today.'
        : 'Nothing is planned for the rest of today.';
  }

  /// The first timed task in the next seven days, if today has nothing left.
  Future<String?> _nextTimedAhead(String today) async {
    for (var d = 1; d <= 7; d++) {
      final day = addDays(today, d);
      final timed = <(int, String)>[
        for (final o in await tasks.occurrencesBetween(day, day))
          if (!o.done && o.task.timeMinutes != null)
            (o.task.timeMinutes!, o.task.title),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      if (timed.isNotEmpty) {
        final (at, title) = timed.first;
        return 'Next: $title, ${dayLabel(day, today).toLowerCase()} at '
            '${clockText(at)}.';
      }
    }
    return null;
  }

  Future<String> _today() async {
    final today = ctx.today();
    final occ = await tasks.occurrencesBetween(today, today);
    final events = calendar
        .mergedItemsOf(await calendar.watchRange(today, today).first)
        .length;
    if (occ.isEmpty && events == 0) return 'Nothing is planned for today.';
    final done = occ.where((o) => o.done).length;
    final left = occ.length - done;
    final parts = <String>[
      if (occ.isNotEmpty) '$left to do and $done done',
      if (events > 0) '$events ${events == 1 ? 'event' : 'events'}',
    ];
    return 'Today: ${parts.join(', ')}.';
  }

  Future<String> _yesterday() async {
    final String today = ctx.today();
    final String day = addDays(today, -1);
    final String heading = _dayHeading(day);
    final List<String> lines = <String>[];

    final List<Habit> habitRows = await db.select(db.habits).get();
    final List<HabitEntry> allEntries = await db.select(db.habitEntries).get();
    final List<HabitStep> allSteps = await db.select(db.habitSteps).get();
    final Map<String, int> stepCounts = {};
    for (final s in allSteps) {
      stepCounts[s.habitId] = (stepCounts[s.habitId] ?? 0) + 1;
    }
    final Map<String, List<HabitEntry>> entriesByHabit = {};
    for (final e in allEntries) {
      (entriesByHabit[e.habitId] ??= []).add(e);
    }
    var keptHabits = 0;
    var plannedHabits = 0;
    final List<String> missed = <String>[];
    for (final h in habitRows) {
      final List<HabitEntry> entries =
          entriesByHabit[h.id] ?? const <HabitEntry>[];
      final String began = _past.beginDay(h, entries) ?? today;
      final counts = _past.countDays(
        habit: h,
        stepCount: stepCounts[h.id] ?? 0,
        entriesByDay: {for (final e in entries) e.day: e},
        beganDay: began,
        fromDay: day,
        toDay: day,
      );
      if (counts.planned == 0) continue;
      plannedHabits += counts.planned;
      keptHabits += counts.kept;
      if (counts.kept < counts.planned) missed.add(clipName(h.name, 50));
    }
    if (plannedHabits > 0) {
      final String missedText = missed.isEmpty
          ? ''
          : ', missed ${joinNames(missed)}';
      lines.add('- **Habits**: $keptHabits of $plannedHabits kept$missedText');
    }

    final occ = await tasks.occurrencesBetween(day, day);
    if (occ.isNotEmpty) {
      final int done = occ.where((o) => o.done).length;
      final List<String> left = [
        for (final o in occ)
          if (!o.done) clipName(o.task.title, 50),
      ];
      final String leftText = left.isEmpty ? '' : ', left: ${joinNames(left)}';
      lines.add('- **Tasks**: $done of ${occ.length} done$leftText');
    }

    final List<Meal> meals = await (db.select(
      db.meals,
    )..where((m) => m.day.equals(day))).get();
    if (meals.isNotEmpty) {
      final List<String> ids = [for (final m in meals) m.id];
      final items = await (db.select(
        db.mealItems,
      )..where((i) => i.mealId.isIn(ids))).get();
      if (items.isNotEmpty) {
        final int kcal = items
            .fold<double>(0, (s, i) => s + i.kcal * i.servings)
            .round();
        lines.add('- **Food**: $kcal kcal');
      }
    }

    final List<MoneyTransaction> expenses = await (db.select(
      db.transactions,
    )..where((t) => t.kind.equals('expense') & t.day.equals(day))).get();
    if (expenses.isNotEmpty) {
      final int total = expenses.fold<int>(0, (s, t) => s + t.amountMinor);
      lines.add('- **Spent**: ${await money.cash(total)}');
    }

    if (lines.isEmpty) {
      return 'Nothing was logged yesterday, $heading.';
    }
    return 'Yesterday, $heading:\n${lines.join('\n')}';
  }

  Future<String> _consistency() async {
    final String today = ctx.today();
    final List<Habit> habits = await db.select(db.habits).get();
    if (habits.isEmpty) return 'No habits are saved yet.';
    final List<HabitEntry> allEntries = await db.select(db.habitEntries).get();
    final List<HabitStep> allSteps = await db.select(db.habitSteps).get();
    final Map<String, int> stepCounts = {};
    for (final s in allSteps) {
      stepCounts[s.habitId] = (stepCounts[s.habitId] ?? 0) + 1;
    }
    final Map<String, List<HabitEntry>> entriesByHabit = {};
    for (final e in allEntries) {
      (entriesByHabit[e.habitId] ??= []).add(e);
    }
    final String from = addDays(today, -7);
    final String to = addDays(today, -1);
    final List<({Habit habit, int kept, int planned})> rows = [];
    for (final h in habits) {
      final List<HabitEntry> entries =
          entriesByHabit[h.id] ?? const <HabitEntry>[];
      final String began = _past.beginDay(h, entries) ?? today;
      final counts = _past.countDays(
        habit: h,
        stepCount: stepCounts[h.id] ?? 0,
        entriesByDay: {for (final e in entries) e.day: e},
        beganDay: began,
        fromDay: from,
        toDay: to,
      );
      if (counts.planned == 0) continue;
      rows.add((habit: h, kept: counts.kept, planned: counts.planned));
    }
    if (rows.isEmpty) {
      return 'Your habits only started today, so there is nothing to compare '
          'yet.';
    }
    rows.sort((a, b) {
      final c = b.kept.compareTo(a.kept);
      if (c != 0) return c;
      final p = b.planned.compareTo(a.planned);
      if (p != 0) return p;
      return a.habit.name.toLowerCase().compareTo(b.habit.name.toLowerCase());
    });
    final shown = rows.take(8).toList();
    final more = rows.length - shown.length;
    final HabitRepository repo = HabitRepository(db, ctx);
    final List<String> lines = [];
    for (final r in shown) {
      final int streak = await repo.streak(r.habit.id);
      lines.add(
        '- **${clipName(r.habit.name, 50)}**: ${r.kept} of ${r.planned} '
        'days, streak $streak',
      );
    }
    if (more > 0) lines.add('- And $more more in Habits');
    return 'Last 7 days, not counting today:\n${lines.join('\n')}';
  }

  Future<String> _foodLeft() async {
    final today = ctx.today();
    final goal = await settings.getInt(SettingKeys.kcalGoal, fallback: 2100);
    final proteinGoal = await settings.getInt(
      SettingKeys.proteinGoalG,
      fallback: 120,
    );
    final totals = await food.totalsBetween(today, today);
    final eaten = totals.kcal.round();
    final proteinLeft = (proteinGoal - totals.proteinG).round();
    final protein = proteinLeft > 0
        ? '$proteinLeft g protein is left.'
        : 'You have reached your protein goal.';
    if (eaten == 0) {
      return 'Nothing logged yet today, so $goal kcal is left. '
          '$proteinGoal g protein is left.';
    }
    final left = goal - eaten;
    if (left < 0) {
      return "You are ${-left} kcal over today's goal of $goal. $protein";
    }
    return '$left kcal left today ($eaten of $goal). $protein';
  }

  Future<String> _budgetLeft() async {
    final month = ctx.today().substring(0, 7);
    final budget = await money.monthBudget(month);
    if (budget.budgetMinor == 0) {
      return 'No monthly limits are set yet.';
    }
    final aside = await _wishes.aside(month);
    final saved = aside > 0
        ? ' That is after setting aside ${await money.cash(aside)} for your '
              'wishes.'
        : '';
    final cash = await money.cash(budget.leftMinor.abs());
    if (budget.leftMinor < 0) {
      return '$cash over budget this month.$saved';
    }
    final perDay = await money.cash(budget.perDayMinor);
    final days = budget.daysLeft;
    return '$cash left this month, $perDay a day for $days '
        '${days == 1 ? 'day' : 'days'}.$saved';
  }

  Future<String> _week() async {
    final today = ctx.today();
    final from = addDays(today, -6);
    final occ = await tasks.occurrencesBetween(from, today);
    final done = occ.where((o) => o.done).length;
    final spent = await _spentBetween(from, today);
    final kcal = (await food.totalsBetween(from, today)).kcal.round();
    if (occ.isEmpty && spent == 0 && kcal == 0) {
      return 'Nothing logged in the last 7 days yet.';
    }
    final spentText = await money.cash(spent);
    return 'Last 7 days: $done ${done == 1 ? 'task' : 'tasks'} done, '
        '$spentText spent, about ${kcal ~/ 7} kcal a day.';
  }

  Future<int> _spentBetween(String from, String to) async {
    final rows =
        await (db.select(db.transactions)..where(
              (t) =>
                  t.kind.equals('expense') &
                  (t.day.isBiggerThanValue(from) | t.day.equals(from)) &
                  (t.day.isSmallerThanValue(to) | t.day.equals(to)),
            ))
            .get();
    return rows.fold<int>(0, (s, t) => s + t.amountMinor);
  }
}

/// One title in a day answer, with every time it happens that day.
class _DayItem {
  _DayItem(this.title);

  final String title;
  final Set<int> times = <int>{};

  int? get firstTime {
    if (times.isEmpty) return null;
    return times.reduce((a, b) => a < b ? a : b);
  }
}
