/// Live data for the Insights page: the last 7 days of tasks, habits,
/// calories and spending, plus the settings and suggestions the page needs.
library;

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Table;

import '../../app_providers.dart';
import '../../data/data.dart';

/// Per-day habit counts for the Insights "Habits" metric: how many planned
/// habits were finished each day, and how many were planned.
class HabitWeek {
  const HabitWeek({
    required this.done,
    required this.planned,
    required this.habitCount,
  });

  /// 7 entries, oldest first, ending today: habits fully done that day.
  final List<int> done;

  /// 7 entries, oldest first: habits planned for that weekday.
  final List<int> planned;

  /// Habits that exist at all (planned or not).
  final int habitCount;
}

/// The 7 days the Insights charts cover: today and the six before it.
class InsightWeek {
  const InsightWeek({required this.from, required this.to});

  /// `yyyy-MM-dd`, six days before today.
  final String from;

  /// `yyyy-MM-dd`, today.
  final String to;

  /// The seven day keys, oldest first.
  List<String> get days => [for (var i = 0; i < 7; i++) addDays(from, i)];
}

/// The current `yyyy-MM-dd` day for Insights and Analytics. Emits right
/// away, again at each local midnight, and whenever the app returns to the
/// foreground, so the week windows and day labels follow the clock while
/// the app stays open.
final insightTodayProvider = StreamProvider.autoDispose<String>((ref) {
  final AppClock clock = ref.watch(appClockProvider);
  late StreamController<String> controller;
  Timer? timer;
  AppLifecycleListener? lifecycle;
  var cancelled = false;

  void emit() {
    if (!cancelled && !controller.isClosed) controller.add(clock.today());
  }

  void scheduleMidnight() {
    final DateTime now = clock.now();
    final DateTime next = DateTime(now.year, now.month, now.day + 1);
    timer?.cancel();
    timer = Timer(next.difference(now), () {
      emit();
      scheduleMidnight();
    });
  }

  controller = StreamController<String>(
    onListen: () {
      emit();
      scheduleMidnight();
      lifecycle = AppLifecycleListener(onResume: emit);
    },
    onCancel: () {
      cancelled = true;
      timer?.cancel();
      lifecycle?.dispose();
      lifecycle = null;
      return controller.close();
    },
  );
  return controller.stream;
});

/// The current insight week, from the app clock.
final insightWeekProvider = Provider<InsightWeek>((ref) {
  ref.watch(insightTodayProvider);
  final String today = ref.watch(appClockProvider).today();
  return InsightWeek(from: addDays(today, -6), to: today);
});

/// Daily calorie goal from settings, 2100 until settings load.
final insightKcalGoalProvider = Provider<int>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  return SettingsRepository.intOf(
    all ?? const <String, Setting>{},
    SettingKeys.kcalGoal,
    fallback: 2100,
  );
});

/// Whether weekly suggestions show on Insights (`suggestionsInsights`).
final insightTipsOnProvider = Provider<bool>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  return (all?[SettingKeys.suggestionsInsights]?.value ?? 'true') == 'true';
});

/// The currency setting, `Rs` until settings have loaded.
final insightCurrencyProvider = Provider<String>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  final String? value = all?[SettingKeys.currency]?.value;
  return value == null || value.isEmpty ? 'Rs' : value;
});

/// Task occurrences for the insight week. The read goes through
/// [TaskRepository.occurrencesBetween]; [watchTables] re-runs it whenever the
/// tasks or completions tables change.
final weekTaskOccurrencesProvider =
    StreamProvider.autoDispose<List<TaskOccurrence>>((ref) {
      final AuroraDatabase db = ref.watch(databaseProvider);
      final TaskRepository repo = ref.watch(taskRepositoryProvider);
      final InsightWeek week = ref.watch(insightWeekProvider);
      return watchTables(db, <TableInfo<Table, dynamic>>[
        db.tasks,
        db.taskCompletions,
      ], () => repo.occurrencesBetween(week.from, week.to));
    });

/// Planned vs. finished habits per day for the insight week.
///
/// Stopgap like `habitStepsProvider`: HabitRepository has no weekly read, so
/// this watches the three habit tables and computes with the repository's
/// public [parseWeekdays] and [HabitRepository.isDone] helpers.
final habitWeekProvider = StreamProvider.autoDispose<HabitWeek>((ref) {
  ref.watch(insightTodayProvider);
  final AuroraDatabase db = ref.watch(databaseProvider);
  final AppClock ctx = ref.watch(appClockProvider);
  return watchTables(
    db,
    <TableInfo<Table, dynamic>>[db.habits, db.habitSteps, db.habitEntries],
    () async {
      final String today = ctx.today();
      final InsightWeek week = InsightWeek(from: addDays(today, -6), to: today);
      final List<Habit> habits = await db.select(db.habits).get();
      final List<HabitStep> steps = await db.select(db.habitSteps).get();
      final List<HabitEntry> entries = await db.select(db.habitEntries).get();
      final Map<String, int> stepCount = <String, int>{};
      for (final HabitStep s in steps) {
        stepCount[s.habitId] = (stepCount[s.habitId] ?? 0) + 1;
      }
      final Map<String, HabitEntry> entryByKey = <String, HabitEntry>{
        for (final HabitEntry e in entries) '${e.habitId}${e.day}': e,
      };
      final List<int> done = List<int>.filled(7, 0);
      final List<int> planned = List<int>.filled(7, 0);
      for (final Habit h in habits) {
        final Set<int> weekdays = parseWeekdays(h.weekdays);
        // Days before the habit existed are not planned days; counting them
        // would read as missed days the person never had a chance at.
        final String? createdDay = _habitCreatedDay(h.createdAtUtc, ctx);
        for (var i = 0; i < 7; i++) {
          final String day = week.days[i];
          if (createdDay != null && day.compareTo(createdDay) < 0) continue;
          if (!weekdays.contains(weekdayOf(day))) continue;
          planned[i]++;
          final HabitEntry? entry = entryByKey['${h.id}$day'];
          if (HabitRepository.isDone(h, stepCount[h.id] ?? 0, entry)) {
            done[i]++;
          }
        }
      }
      return HabitWeek(done: done, planned: planned, habitCount: habits.length);
    },
  );
});

/// The local `yyyy-MM-dd` a habit was created on, or null when its
/// createdAtUtc cannot be read (then every day counts as planned).
String? _habitCreatedDay(String createdAtUtc, AppClock ctx) {
  final DateTime? at = DateTime.tryParse(createdAtUtc);
  if (at == null) return null;
  return dayInZone(at.toUtc(), ctx.zoneName, ctx.zones);
}

/// Calories eaten per day for the insight week (oldest first).
final weekKcalProvider = StreamProvider.autoDispose<List<DayAmount>>((ref) {
  ref.watch(insightTodayProvider);
  return ref.watch(foodRepositoryProvider).watchWeekKcal();
});

/// Spending per day for the insight week, in major currency units.
final weekSpendProvider = StreamProvider.autoDispose<List<DayAmount>>((ref) {
  ref.watch(insightTodayProvider);
  return ref.watch(moneyRepositoryProvider).watchWeeklySpend();
});

/// Open suggestions Insights can act on: schedule and food tips, the two the
/// design's "What I'd change" cards cover.
final insightSuggestionsProvider = StreamProvider.autoDispose<List<Suggestion>>(
  (ref) {
    return ref
        .watch(suggestionRepositoryProvider)
        .watchOpen()
        .map(
          (List<Suggestion> all) => all
              .where((Suggestion s) => s.kind == 'task' || s.kind == 'food')
              .toList(),
        );
  },
);

/// `yyyy-MM-dd` -> minor units for money formatting.
int minorOf(double major) => (major * 100).round();

/// Analytics totals for the last 7 days: change count, Aurora's share, the
/// per-day bars and per-kind counts.
final analyticsSummaryProvider = StreamProvider.autoDispose<AnalyticsSummary>((
  ref,
) {
  ref.watch(insightTodayProvider);
  return ref.watch(historyRepositoryProvider).watchAnalytics();
});

/// Visible change history, newest first, optionally filtered to one [kind]
/// (`null` shows everything). Re-reads at midnight so the Today/Yesterday
/// day labels stay right while the app stays open.
final analyticsHistoryProvider = StreamProvider.autoDispose
    .family<List<ChangeEntry>, String?>((ref, kind) {
      ref.watch(insightTodayProvider);
      return ref.watch(historyRepositoryProvider).watchHistory(kind: kind);
    });

/// Whether change tracking is on (`trackChanges`, on by default).
final analyticsTrackingProvider = Provider<bool>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  return SettingsRepository.boolOf(
    all ?? const <String, Setting>{},
    SettingKeys.trackChanges,
    fallback: true,
  );
});
