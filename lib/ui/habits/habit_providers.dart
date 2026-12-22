/// Live habit data for the habit screens, built on the repositories.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../today/agenda_data.dart';
import 'habit_view.dart';

/// The `habitView` setting: 'stack' (swipeable cards) or 'row' (side by
/// side). Anything else falls back to 'stack', the seeded default.
final habitViewModeProvider = Provider<String>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  final String? value = all?[SettingKeys.habitView]?.value;
  return value == 'row' ? 'row' : 'stack';
});

/// Every habit, oldest first. Live.
final habitListProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(habitRepositoryProvider).watchAll(),
);

/// Today's `yyyy-MM-dd` from the app clock. Rebuilds at each local midnight
/// and when the app returns to the foreground, through the shared
/// [todayKeyProvider] ticker, so the habits on show never go stale.
final habitTodayProvider = Provider<String>((ref) {
  ref.watch(todayKeyProvider);
  return ref.watch(appClockProvider).today();
});

/// Today's entries across all habits. Live.
final habitTodayEntriesProvider = StreamProvider<List<HabitEntry>>(
  (ref) => ref
      .watch(habitRepositoryProvider)
      .watchEntriesOn(ref.watch(habitTodayProvider)),
);

/// Streak and 28-day grid for one habit. Live.
final habitProgressProvider = StreamProvider.family<HabitProgress, String>(
  (ref, String habitId) =>
      ref.watch(habitRepositoryProvider).watchProgress(habitId),
);

/// The ordered routine steps of one habit. Live.
final habitStepsProvider = StreamProvider.family<List<HabitStep>, String>(
  (ref, String habitId) =>
      ref.watch(habitRepositoryProvider).watchSteps(habitId),
);

/// Every habit with its steps, today's entry and progress, oldest first.
///
/// Loading until all of them have arrived; an error from any of them is
/// passed on so screens can show a toast.
final habitViewsProvider = Provider<AsyncValue<List<HabitVm>>>((ref) {
  final AsyncValue<List<Habit>> habits = ref.watch(habitListProvider);
  final AsyncValue<List<HabitEntry>> entries = ref.watch(
    habitTodayEntriesProvider,
  );
  if (habits.hasError) return _error(habits);
  if (entries.hasError) return _error(entries);
  final List<Habit>? list = habits.value;
  final List<HabitEntry>? todayRows = entries.value;
  if (list == null || todayRows == null) return const AsyncLoading();

  final String today = ref.watch(habitTodayProvider);
  final Map<String, HabitEntry> byHabit = <String, HabitEntry>{
    for (final HabitEntry e in todayRows) e.habitId: e,
  };
  final List<Habit> ordered = <Habit>[...list]
    ..sort((Habit a, Habit b) {
      final int c = a.createdAtUtc.compareTo(b.createdAtUtc);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

  final List<HabitVm> views = <HabitVm>[];
  var loading = false;
  for (final Habit h in ordered) {
    final AsyncValue<List<HabitStep>> steps = ref.watch(
      habitStepsProvider(h.id),
    );
    final AsyncValue<HabitProgress> progress = ref.watch(
      habitProgressProvider(h.id),
    );
    if (steps.hasError) return _error(steps);
    if (progress.hasError) return _error(progress);
    final List<HabitStep>? s = steps.value;
    final HabitProgress? p = progress.value;
    if (s == null || p == null) {
      loading = true;
      continue;
    }
    views.add(
      HabitVm(
        habit: h,
        steps: s,
        entry: byHabit[h.id],
        progress: p,
        today: today,
      ),
    );
  }
  if (loading) return const AsyncLoading();
  return AsyncData<List<HabitVm>>(views);
});

AsyncValue<T> _error<T>(AsyncValue<Object?> from) => AsyncError<T>(
  from.error ?? StateError('habit read failed'),
  from.stackTrace ?? StackTrace.empty,
);
