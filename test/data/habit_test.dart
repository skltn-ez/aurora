import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  // Weekdays Mon-Fri only, so weekend gaps never break the streak.
  const weekdays = {0, 1, 2, 3, 4};

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9)); // Monday
  });

  tearDown(() => env.close());

  test('check habit: entry, done flag and streak', () async {
    final habit = await env.habits.createHabit(
      name: 'Read',
      kind: 'check',
      weekdays: weekdays,
    );
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-21', value: 1);
    final entry = await env.habits.entryOn(habit.id, '2025-12-21');
    expect(entry?.value, 1);

    // Sunday the 21st is unplanned for this habit? 2025-12-21 is a Sunday.
    // Use Monday 15th..Friday 19th instead for a clean Mon-Fri streak.
    for (final d in ['15', '16', '17', '18', '19']) {
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-$d', value: 1);
    }
    // Today (Mon 22nd) planned but not done: streak still counts the five
    // finished days, per the design's "undone today doesn't break" rule.
    expect(await env.habits.streak(habit.id), 5);

    await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 1);
    expect(await env.habits.streak(habit.id), 6);

    final progress = await env.habits.progress(habit.id);
    expect(progress.grid.length, 28);
    expect(progress.grid.last.day, '2025-12-22');
    expect(progress.grid.last.done, isTrue);
    expect(progress.doneToday, isTrue);
    expect(progress.streak, 6);
    // Weekends in the grid are unplanned.
    expect(
      progress.grid.firstWhere((c) => c.day == '2025-11-30').planned,
      isFalse,
    );
    expect(
      progress.grid.firstWhere((c) => c.day == '2025-12-01').planned,
      isTrue,
    );
  });

  test('a missed planned day breaks the streak', () async {
    final habit = await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      weekdays: weekdays,
    );
    for (final d in ['15', '16', '17', '18']) {
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-$d', value: 1);
    }
    // Friday 19th missed; asOf Saturday 20th (unplanned) the streak is 0
    // because the most recent planned day was not done.
    expect(await env.habits.streak(habit.id, asOfDay: '2025-12-20'), 0);
    // But as of Thursday 18th it was 4.
    expect(await env.habits.streak(habit.id, asOfDay: '2025-12-18'), 4);
  });

  test('count habit tracks amount against goal', () async {
    final habit = await env.habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
      weekdays: weekdays,
    );
    await env.habits.adjustCount(habit.id, '2025-12-22', 3);
    var entry = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(entry?.value, 3);

    await env.habits.adjustCount(habit.id, '2025-12-22', -10);
    entry = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(entry?.value, 0); // floored at 0

    await env.habits.adjustCount(habit.id, '2025-12-22', 8);
    entry = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(HabitRepository.isDone(habit, 0, entry), isTrue);
    expect(HabitRepository.share(habit, 0, entry), 1.0);
  });

  test('routine habit toggles steps', () async {
    final habit = await env.habits.createHabit(
      name: 'Morning routine',
      kind: 'steps',
      steps: ['Brush', 'Stretch', 'Plan day'],
      weekdays: weekdays,
    );
    await env.habits.toggleStep(habit.id, '2025-12-22', 0);
    await env.habits.toggleStep(habit.id, '2025-12-22', 2);
    final entry = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(entry?.doneSteps, '0,2');
    expect(HabitRepository.share(habit, 3, entry), closeTo(2 / 3, 0.001));
    expect(HabitRepository.isDone(habit, 3, entry), isFalse);

    await env.habits.toggleStep(habit.id, '2025-12-22', 1);
    final done = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(HabitRepository.isDone(habit, 3, done), isTrue);

    // Toggling a done step removes it.
    await env.habits.toggleStep(habit.id, '2025-12-22', 0);
    final undone = await env.habits.entryOn(habit.id, '2025-12-22');
    expect(undone?.doneSteps, isNot(contains('0')));
  });

  test('deleteHabit removes steps and entries with it', () async {
    final habit = await env.habits.createHabit(
      name: 'Routine',
      kind: 'steps',
      steps: ['One'],
    );
    await env.habits.setEntry(
      habitId: habit.id,
      day: '2025-12-22',
      doneSteps: {0},
    );
    await env.habits.deleteHabit(habit.id);
    expect(await env.habits.entryOn(habit.id, '2025-12-22'), isNull);
    final steps = await (env.db.select(
      env.db.habitSteps,
    )..where((s) => s.habitId.equals(habit.id))).get();
    expect(steps, isEmpty);
  });

  test('watchSteps emits the ordered routine steps', () async {
    final habit = await env.habits.createHabit(
      name: 'Routine',
      kind: 'steps',
      steps: ['One', 'Two', 'Three'],
    );
    final first = await env.habits.watchSteps(habit.id).first;
    expect(first.map((s) => s.body), ['One', 'Two', 'Three']);
    expect(first.map((s) => s.position), [0, 1, 2]);

    final updated = await nextEmission(
      env.habits.watchSteps(habit.id),
      () => env.habits.updateHabit(habit, steps: ['Only']),
    );
    expect(updated.map((s) => s.body), ['Only']);
  });

  test('watchDueOn filters by weekday', () async {
    await env.habits.createHabit(name: 'Everyday', kind: 'check');
    await env.habits.createHabit(
      name: 'Weekday only',
      kind: 'check',
      weekdays: weekdays,
    );
    // 2025-12-27 is a Saturday.
    final due = await env.habits.watchDueOn('2025-12-27').first;
    expect(due.map((h) => h.name), ['Everyday']);
  });
}
