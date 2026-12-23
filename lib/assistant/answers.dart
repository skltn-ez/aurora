/// Questions answered in plain sentences from the database. Every answer
/// reads the clock on the day it is asked, so it is right at midnight and at
/// the end of a month.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/matching.dart';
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

  Future<String> answer(QuestionKind kind) => switch (kind) {
    QuestionKind.whatsNext => _whatsNext(),
    QuestionKind.tomorrow => _tomorrow(),
    QuestionKind.today => _today(),
    QuestionKind.foodLeft => _foodLeft(),
    QuestionKind.budgetLeft => _budgetLeft(),
    QuestionKind.weekSummary => _week(),
  };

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
    final items = <(int?, String)>[];
    for (final o in await tasks.occurrencesBetween(day, day)) {
      if (o.done) continue;
      items.add((o.timeMinutes, o.task.title));
    }
    final events = calendar.mergedItemsOf(
      await calendar.watchRange(day, day).first,
    );
    for (final e in events) {
      items.add((e.allDay ? null : e.startMinutes, e.title));
    }
    if (items.isEmpty) {
      return 'Nothing is planned for ${label.toLowerCase()}, $heading.';
    }
    items.sort((a, b) {
      final at = a.$1;
      final bt = b.$1;
      if (at == null && bt == null) return a.$2.compareTo(b.$2);
      if (at == null) return 1;
      if (bt == null) return -1;
      final byTime = at.compareTo(bt);
      return byTime != 0 ? byTime : a.$2.compareTo(b.$2);
    });
    final shown = items.take(6).toList();
    final more = items.length - shown.length;
    String body;
    if (more > 0) {
      body = '${shown.map(_itemText).join(', ')} and $more more';
    } else if (shown.length == 1) {
      body = _itemText(shown.single);
    } else {
      body =
          '${shown.take(shown.length - 1).map(_itemText).join(', ')} and '
          '${_itemText(shown.last)}';
    }
    return '$label, $heading: $body.';
  }

  String _itemText((int?, String) item) {
    final (at, title) = item;
    return at == null ? title : '$title at ${clockText(at)}';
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

  Future<String> _foodLeft() async {
    final today = ctx.today();
    final goal = await settings.getInt(SettingKeys.kcalGoal, fallback: 2100);
    final eaten = (await food.totalsBetween(today, today)).kcal.round();
    if (eaten == 0) {
      return 'Nothing logged yet today, so $goal kcal is left.';
    }
    final left = goal - eaten;
    if (left < 0) {
      return "You are ${-left} kcal over today's goal of $goal.";
    }
    return '$left kcal left today ($eaten of $goal).';
  }

  Future<String> _budgetLeft() async {
    final month = ctx.today().substring(0, 7);
    final budget = await money.monthBudget(month);
    if (budget.budgetMinor == 0) {
      return 'No monthly limits are set yet.';
    }
    final cash = await money.cash(budget.leftMinor.abs());
    if (budget.leftMinor < 0) {
      return '$cash over budget this month.';
    }
    final perDay = await money.cash(budget.perDayMinor);
    final days = budget.daysLeft;
    return '$cash left this month, $perDay a day for $days '
        '${days == 1 ? 'day' : 'days'}.';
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
