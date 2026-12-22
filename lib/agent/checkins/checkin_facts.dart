/// The data the check-in rules read, loaded once from the database for one
/// moment. Rules are pure functions of this, which keeps them testable with a
/// fixed clock.
library;

import 'package:drift/drift.dart';

import '../../data/data.dart';

/// How far back the rules look for moves, misses and completions.
const int checkInWindowDays = 30;

class CheckInFacts {
  CheckInFacts({
    required this.now,
    required this.today,
    required this.zone,
    required this.zones,
    required this.tasks,
    required this.completions,
    required this.taskChanges,
    required this.habits,
    required this.habitSteps,
    required this.habitEntries,
    required this.bills,
    required this.categories,
    required this.monthExpenses,
    required this.meals,
    required this.mealItems,
    required this.tomorrowTimedCount,
    required this.kcalGoal,
    required this.switches,
  });

  /// The instant the rules were asked about.
  final DateTime now;

  /// Local day of [now], `yyyy-MM-dd`.
  final String today;
  final String zone;
  final ZoneResolver zones;

  final List<Task> tasks;
  final List<TaskCompletion> completions;

  /// Task update rows from the change log (not undo rows), last 30 days.
  final List<ChangeLog> taskChanges;

  final List<Habit> habits;
  final Map<String, int> habitSteps;
  final List<HabitEntry> habitEntries;
  final List<Bill> bills;
  final List<Category> categories;
  final List<MoneyTransaction> monthExpenses;
  final List<Meal> meals;
  final List<MealItem> mealItems;

  /// Timed tasks plus timed calendar events on tomorrow.
  final int tomorrowTimedCount;
  final int kcalGoal;

  /// Group name to its settings switch.
  final Map<String, bool> switches;

  bool on(String group) => switches[group] ?? true;

  /// Minute of day of [utc] in the device zone.
  int minuteOf(DateTime utc) => minuteOfDayInZone(utc, zone, zones);

  /// Local day of [utc].
  String dayOf(DateTime utc) => dayInZone(utc, zone, zones);

  static Future<CheckInFacts> load(
    AuroraDatabase db,
    AppClock ctx,
    DateTime now,
  ) async {
    final zone = await zoneFor(db, ctx);
    final zones = ctx.zones;
    final today = dayInZone(now.toUtc(), zone, zones);
    final from30 = addDays(today, -checkInWindowDays);
    final from60 = addDays(today, -60);
    final from14 = addDays(today, -14);
    final tomorrow = addDays(today, 1);
    final month = monthKey(today);

    final tasks = await db.select(db.tasks).get();
    final completions = await db.select(db.taskCompletions).get();
    final changes =
        await (db.select(db.changeLogs)..where(
              (c) =>
                  c.kind.equals('task') &
                  c.undoOf.isNull() &
                  c.undone.equals(false) &
                  c.day.isBiggerOrEqualValue(from30),
            ))
            .get();
    final habits = await db.select(db.habits).get();
    final steps = await db.select(db.habitSteps).get();
    final entries = await (db.select(
      db.habitEntries,
    )..where((e) => e.day.isBiggerOrEqualValue(from60))).get();
    final bills = await (db.select(
      db.bills,
    )..where((b) => b.settled.equals(false))).get();
    final categories = await (db.select(
      db.categories,
    )..where((c) => c.kind.equals('expense'))).get();
    final expenses = await (db.select(
      db.transactions,
    )..where((t) => t.kind.equals('expense') & t.day.like('$month%'))).get();
    final meals =
        await (db.select(db.meals)..where(
              (m) =>
                  m.day.isBiggerOrEqualValue(from14) &
                  m.day.isSmallerThanValue(today),
            ))
            .get();
    final items = meals.isEmpty
        ? <MealItem>[]
        : await (db.select(
            db.mealItems,
          )..where((i) => i.mealId.isIn([for (final m in meals) m.id]))).get();
    final tomorrowOccurrences = await TaskRepository(
      db,
      ctx,
    ).occurrencesBetween(tomorrow, tomorrow);
    final tomorrowEvents = await (db.select(
      db.calendarEvents,
    )..where((e) => e.day.equals(tomorrow) & e.allDay.equals(false))).get();
    final timedTasks = tomorrowOccurrences
        .where((o) => o.timeMinutes != null && !isSampleId(o.task.id))
        .length;
    final timedEvents = tomorrowEvents
        .where((e) => e.startMinutes != null)
        .length;

    final settings = await db.select(db.settings).get();
    final byKey = {for (final s in settings) s.key: s.value};
    bool flag(String key) => byKey[key] != 'false';

    // Sample data never leads to a suggestion, a notification or a memory.
    List<T> real<T>(List<T> rows, String Function(T) id) => [
      for (final row in rows)
        if (!isSampleId(id(row))) row,
    ];

    return CheckInFacts(
      now: now.toUtc(),
      today: today,
      zone: zone,
      zones: zones,
      tasks: real(tasks, (t) => t.id),
      completions: real(completions, (c) => c.taskId),
      taskChanges: changes,
      habits: real(habits, (h) => h.id),
      habitSteps: {
        for (final h in habits)
          h.id: steps.where((s) => s.habitId == h.id).length,
      },
      habitEntries: real(entries, (e) => e.habitId),
      bills: real(bills, (b) => b.id),
      categories: categories,
      monthExpenses: real(expenses, (t) => t.id),
      meals: real(meals, (m) => m.id),
      mealItems: real(items, (i) => i.mealId),
      tomorrowTimedCount: timedTasks + timedEvents,
      kcalGoal: int.tryParse(byKey[SettingKeys.kcalGoal] ?? '') ?? 2100,
      switches: {
        'schedule': flag(SettingKeys.suggestionsSchedule),
        'food': flag(SettingKeys.suggestionsFood),
        'money': flag(SettingKeys.suggestionsMoney),
        'insights': flag(SettingKeys.suggestionsInsights),
      },
    );
  }

  static Future<String> zoneFor(AuroraDatabase db, AppClock ctx) async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(SettingKeys.timeZone))).getSingleOrNull();
    final value = row?.value ?? '';
    return value.isEmpty ? ctx.zoneName : value;
  }
}
