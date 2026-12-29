/// Writes for the habit screens. Every write goes through HabitRepository.
///
/// Quick-tap writes run one after another, so each reads the state the one
/// before left behind; a failed write completes with its error and does not
/// stop the writes queued after it. Create, update and delete are not
/// chained: they run inside [HistoryRepository.runUndoable]'s transaction,
/// and waiting behind a queued tap write there could deadlock — the tap's
/// transaction would be waiting on the undoable one.
library;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import 'habit_view.dart';

final habitActionsProvider = Provider<HabitActions>(
  (ref) => HabitActions(
    habits: ref.watch(habitRepositoryProvider),
    clock: ref.watch(appClockProvider),
  ),
);

class HabitActions {
  HabitActions({required this.habits, required this.clock});

  final HabitRepository habits;
  final AppClock clock;

  Future<void> _chain = Future<void>.value();

  Future<T> _run<T>(Future<T> Function() op) {
    final Future<T> result = _chain.then((_) => op());
    _chain = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  String get today => clock.today();

  /// The row button: check habits flip, count habits add one step. Count
  /// habits that are full and routines open their sheet instead; the caller
  /// handles that. Auto habits never write here: the phone's counter owns
  /// their entries.
  Future<void> tapRow(HabitVm vm) {
    if (vm.isCheck) return setChecked(vm.id, !vm.full);
    if (vm.isCount && !vm.isAuto) return adjustCount(vm.id, vm.stepSize);
    return Future<void>.value();
  }

  /// Flip a check habit for today, reading today's value at write time.
  Future<void> setChecked(String habitId, bool done) => _run(() async {
    final HabitEntry? entry = await habits.entryOn(habitId, today);
    final bool wasDone = (entry?.value ?? 0) > 0;
    if (wasDone == done) return;
    await habits.setEntry(habitId: habitId, day: today, value: done ? 1 : 0);
  });

  /// Add [delta] to a count habit today. Negative values are floored at 0 by
  /// the repository.
  Future<void> adjustCount(String habitId, int delta) =>
      _run(() => habits.adjustCount(habitId, today, delta));

  /// Tick or untick one routine step today.
  Future<void> toggleStep(String habitId, int position) =>
      _run(() => habits.toggleStep(habitId, today, position));

  /// Save a new habit. Returns once it is written.
  Future<Habit> create({
    required String name,
    required String kind,
    required Set<int> weekdays,
    int? goal,
    String? unit,
    int? reminderMinutes,
    int? reminderEveryMinutes,
    int? reminderUntilMinutes,
    bool atMost = false,
    String note = '',
    bool gapNudge = true,
    List<String> steps = const <String>[],
  }) => habits.createHabit(
    name: name,
    kind: kind,
    goal: goal,
    unit: unit,
    weekdays: weekdays,
    reminderMinutes: reminderMinutes,
    reminderEveryMinutes: reminderEveryMinutes,
    reminderUntilMinutes: reminderUntilMinutes,
    timeZone: reminderMinutes == null ? null : clock.zoneName,
    atMost: atMost,
    note: note,
    gapNudge: gapNudge,
    steps: steps,
  );

  /// Save changes to an existing habit. [steps] replaces the routine steps
  /// (pass an empty list for habits that are not routines), and [stepsFrom]
  /// says where each of them was before.
  Future<void> update(
    Habit habit, {
    required List<String> steps,
    List<int?>? stepsFrom,
  }) => habits.updateHabit(habit, steps: steps, stepsFrom: stepsFrom);

  Future<void> delete(String habitId) => habits.deleteHabit(habitId);
}

/// A habit's new values as the form builds them, for [HabitActions.update].
Habit habitWithChanges(
  Habit current, {
  required String name,
  required String kind,
  required Set<int> weekdays,
  int? goal,
  String? unit,
  int? reminderMinutes,
  int? reminderEveryMinutes,
  int? reminderUntilMinutes,
  bool atMost = false,
  String note = '',
  bool gapNudge = true,
  required String zone,
}) {
  final repeat = cleanHabitRepeat(
    reminderMinutes,
    reminderEveryMinutes,
    reminderUntilMinutes,
  );
  return current.copyWith(
    name: name,
    kind: kind,
    goal: Value<int?>(kind == 'count' ? goal : null),
    unit: Value<String?>(kind == 'count' ? unit : null),
    weekdays: weekdaysCsv(weekdays),
    reminderMinutes: Value<int?>(reminderMinutes),
    reminderEveryMinutes: Value<int?>(repeat?.every),
    reminderUntilMinutes: Value<int?>(repeat?.until),
    timeZone: Value<String?>(reminderMinutes == null ? null : zone),
    atMost: kind == 'count' && atMost,
    note: cleanHabitNote(note),
    gapNudge: gapNudge,
  );
}
