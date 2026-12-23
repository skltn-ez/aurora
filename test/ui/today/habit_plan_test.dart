import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_view.dart';
import 'package:aurora/ui/today/plan_rows.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';

HabitVm _vm(Habit habit, String today) => HabitVm(
  habit: habit,
  steps: const <HabitStep>[],
  entry: null,
  progress: HabitProgress(
    habitId: habit.id,
    streak: 0,
    grid: const <HabitDayCell>[],
    doneToday: false,
  ),
  today: today,
);

List<PlanRow> _rows(Env env, HabitVm vm, AppClock clock) => planRows(
  tasks: const <TaskOccurrence>[],
  events: const <AgendaItem>[],
  habits: <HabitVm>[vm],
  bills: const <Bill>[],
  clock: clock,
  zone: 'UTC',
  calendarNames: const <String, String>{},
  currency: 'Rs',
);

void main() {
  test('a repeating habit is one plan row at its next reminder time', () async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await env.habits.createHabit(
      name: 'Walk',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 22 * 60,
      timeZone: 'UTC',
    );
    final HabitVm vm = _vm(habit, '2025-12-22');
    final AppClock tenThirty = AppClock(
      clock: () => DateTime.utc(2025, 12, 22, 10, 30),
      zoneName: 'UTC',
    );

    final List<PlanRow> rows = _rows(env, vm, tenThirty);
    expect(rows, hasLength(1));
    expect(rows.single.kind, PlanKind.habit);
    expect(rows.single.minutes, 11 * 60);
    expect(rows.single.when, '11:00 am');
  });

  test('after the last reminder the plan row keeps the last time', () async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await env.habits.createHabit(
      name: 'Walk',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 22 * 60,
      timeZone: 'UTC',
    );
    final HabitVm vm = _vm(habit, '2025-12-22');
    final AppClock late = AppClock(
      clock: () => DateTime.utc(2025, 12, 22, 23),
      zoneName: 'UTC',
    );

    final List<PlanRow> rows = _rows(env, vm, late);
    expect(rows, hasLength(1));
    expect(rows.single.minutes, 22 * 60);
    expect(rows.single.when, '10:00 pm');
  });
}
