// A habit can say why it exists (a note), can be a limit, and can nudge about
// long gaps. The three columns arrived in schema version 4 and must survive
// writes, undo, export and restore.
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('schema 4 writes', () {
    late Env env;

    setUp(() {
      env = Env(now: DateTime.utc(2025, 12, 22, 9));
    });

    tearDown(() => env.close());

    test('create carries the note, atMost and gapNudge', () async {
      final Habit habit = await env.habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
        note: '  cut my caffeine to 2 cups a day  ',
        gapNudge: false,
      );
      expect(habit.note, 'cut my caffeine to 2 cups a day');
      expect(habit.atMost, isTrue);
      expect(habit.gapNudge, isFalse);
      // The defaults the design starts from.
      final Habit plain = await env.habits.createHabit(
        name: 'Walk',
        kind: 'check',
      );
      expect(plain.note, '');
      expect(plain.atMost, isFalse);
      expect(plain.gapNudge, isTrue);
    });

    test('atMost only sticks to count habits', () async {
      final Habit check = await env.habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        atMost: true,
      );
      expect(check.atMost, isFalse);
      final Habit steps = await env.habits.createHabit(
        name: 'Morning',
        kind: 'steps',
        atMost: true,
        steps: const <String>['Stretch'],
      );
      expect(steps.atMost, isFalse);
    });

    test('the note is cut to 200 characters', () async {
      final String long = 'a' * 250;
      final Habit habit = await env.habits.createHabit(
        name: 'Read',
        kind: 'check',
        note: long,
      );
      expect(habit.note.length, habitNoteMaxLength);
      final Habit updated = habit.copyWith(note: long, atMost: true);
      await env.habits.updateHabit(updated, steps: const <String>[]);
      final Habit fresh = (await env.db.select(env.db.habits).get()).single;
      expect(fresh.note.length, habitNoteMaxLength);
    });

    test('update and undo carry the note, atMost and gapNudge', () async {
      final Habit habit = await env.habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        note: 'two cups',
      );
      final UndoableAction action = await env.history.runUndoable(() async {
        await env.habits.updateHabit(
          habit.copyWith(note: 'one cup', atMost: true, gapNudge: false),
          steps: const <String>[],
        );
      });
      final Habit after = (await env.db.select(env.db.habits).get()).single;
      expect(after.note, 'one cup');
      expect(after.atMost, isTrue);
      expect(after.gapNudge, isFalse);

      await env.history.undoAction(action);
      final Habit back = (await env.db.select(env.db.habits).get()).single;
      expect(back.note, 'two cups');
      expect(back.atMost, isFalse);
      expect(back.gapNudge, isTrue);
    });

    test('export and restore carry the three fields', () async {
      final Habit habit = await env.habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
        note: 'sleep better',
        gapNudge: false,
      );
      final String json = await env.export.exportJson();
      final Env other = Env(now: DateTime.utc(2025, 12, 22, 10));
      addTearDown(other.close);
      await RestoreService(other.db).restore(json);
      final Habit restored = (await other.db.select(other.db.habits).get())
          .firstWhere((Habit h) => h.name == 'Coffee');
      expect(restored.id, habit.id);
      expect(restored.note, 'sleep better');
      expect(restored.atMost, isTrue);
      expect(restored.gapNudge, isFalse);
    });

    test('an old backup without them restores with the defaults', () async {
      await env.habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
        note: 'sleep better',
        gapNudge: false,
      );
      final Map<String, dynamic> doc =
          jsonDecode(await env.export.exportJson()) as Map<String, dynamic>;
      final Map<String, dynamic> data = doc['data'] as Map<String, dynamic>;
      for (final Object? row in data['habits'] as List<Object?>) {
        final Map<String, dynamic> habit = row! as Map<String, dynamic>;
        habit.remove('note');
        habit.remove('atMost');
        habit.remove('gapNudge');
      }
      final Env other = Env(now: DateTime.utc(2025, 12, 22, 10));
      addTearDown(other.close);
      await RestoreService(other.db).restore(jsonEncode(doc));
      final Habit restored =
          (await other.db.select(other.db.habits).get()).single;
      expect(restored.name, 'Coffee');
      expect(restored.note, '');
      expect(restored.atMost, isFalse);
      expect(restored.gapNudge, isTrue);
    });
  });

  group('a limit habit', () {
    late Env env;

    setUp(() {
      env = Env(now: DateTime.utc(2025, 12, 15, 9)); // Monday
    });

    tearDown(() => env.close());

    Future<Habit> limit({int goal = 2}) => env.habits.createHabit(
      name: 'Coffee',
      kind: 'count',
      goal: goal,
      unit: 'cups',
      atMost: true,
    );

    test('keeps a day at or under the goal, also with no entry', () async {
      final Habit habit = await limit();
      HabitEntry? entry;
      expect(HabitRepository.isKept(habit, 0, entry), isTrue);
      expect(HabitRepository.isDone(habit, 0, entry), isFalse);

      entry = await env.habits.entryOn(habit.id, '2025-12-15');
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-15', value: 1);
      entry = await env.habits.entryOn(habit.id, '2025-12-15');
      expect(HabitRepository.isKept(habit, 0, entry), isTrue);
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-15', value: 2);
      entry = await env.habits.entryOn(habit.id, '2025-12-15');
      expect(HabitRepository.isKept(habit, 0, entry), isTrue);

      await env.habits.setEntry(habitId: habit.id, day: '2025-12-15', value: 3);
      entry = await env.habits.entryOn(habit.id, '2025-12-15');
      expect(HabitRepository.isKept(habit, 0, entry), isFalse);
      expect(HabitRepository.isOverLimit(habit, entry), isTrue);
      // It is never "done", at any amount.
      expect(HabitRepository.isDone(habit, 0, entry), isFalse);
      expect(HabitRepository.share(habit, 0, entry), 1.0);
    });

    test('logging past the limit always works', () async {
      final Habit habit = await limit();
      await env.habits.adjustCount(habit.id, '2025-12-15', 5);
      final HabitEntry entry = (await env.habits.entryOn(
        habit.id,
        '2025-12-15',
      ))!;
      expect(entry.value, 5);
    });

    test('streak counts kept days to yesterday plus today within it', () async {
      final Habit habit = await limit();
      for (final String day in <String>[
        '2025-12-16',
        '2025-12-17',
        '2025-12-18',
        '2025-12-19',
        '2025-12-20',
        '2025-12-21',
      ]) {
        await env.habits.setEntry(habitId: habit.id, day: day, value: 2);
      }
      env.clock.now = DateTime.utc(2025, 12, 22, 9);
      // The day it was made counts too, and no entry is within the limit.
      expect(await env.habits.streak(habit.id), 8);
      // Over the limit today: the kept days up to yesterday remain.
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 3);
      expect(await env.habits.streak(habit.id), 7);
      // Back within it today.
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 2);
      expect(await env.habits.streak(habit.id), 8);
    });

    test('an over day in the past breaks the streak', () async {
      final Habit habit = await limit();
      for (final String day in <String>['2025-12-19', '2025-12-20']) {
        await env.habits.setEntry(habitId: habit.id, day: day, value: 2);
      }
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-21', value: 4);
      env.clock.now = DateTime.utc(2025, 12, 22, 9);
      expect(await env.habits.streak(habit.id), 1);
    });

    test('days before the habit was made are not missed days', () async {
      env.clock.now = DateTime.utc(2025, 12, 19, 9); // Friday
      final Habit habit = await limit();
      for (final String day in <String>[
        '2025-12-16',
        '2025-12-17',
        '2025-12-18',
        '2025-12-19',
      ]) {
        await env.habits.setEntry(habitId: habit.id, day: day, value: 2);
      }
      env.clock.now = DateTime.utc(2025, 12, 22, 9);
      // 19th (Friday), 20th and 21st (weekend) and today, all planned by
      // default; the streak stops at the creation day.
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-20', value: 2);
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-21', value: 2);
      expect(await env.habits.streak(habit.id), 4);
    });

    test('lowering a count keeps the earlier log time', () async {
      final Habit habit = await limit();
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-15', value: 4);
      final String logged = (await env.habits.entryOn(
        habit.id,
        '2025-12-15',
      ))!.atUtc;
      env.clock.advance(const Duration(minutes: 30));
      await env.habits.adjustCount(habit.id, '2025-12-15', -1);
      expect((await env.habits.entryOn(habit.id, '2025-12-15'))!.atUtc, logged);
      env.clock.advance(const Duration(minutes: 30));
      await env.habits.adjustCount(habit.id, '2025-12-15', 1);
      expect(
        (await env.habits.entryOn(habit.id, '2025-12-15'))!.atUtc,
        isNot(logged),
      );
    });

    test('undo brings back the earlier log time', () async {
      final Habit habit = await limit();
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-15', value: 1);
      final String logged = (await env.habits.entryOn(
        habit.id,
        '2025-12-15',
      ))!.atUtc;
      env.clock.advance(const Duration(minutes: 30));
      final UndoableAction action = await env.history.runUndoable(
        () => env.habits.adjustCount(habit.id, '2025-12-15', 1),
      );
      expect(
        (await env.habits.entryOn(habit.id, '2025-12-15'))!.atUtc,
        isNot(logged),
      );
      await env.history.undoAction(action);
      final HabitEntry back = (await env.habits.entryOn(
        habit.id,
        '2025-12-15',
      ))!;
      expect(back.value, 1);
      expect(back.atUtc, logged);
    });

    test('the grid fills kept days, not "done" days', () async {
      final Habit habit = await limit();
      env.clock.now = DateTime.utc(2025, 12, 22, 9);
      await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 3);
      final HabitProgress progress = await env.habits.progress(habit.id);
      expect(progress.grid.last.day, '2025-12-22');
      expect(progress.grid.last.done, isFalse);
      expect(progress.doneToday, isFalse);
    });
  });

  test('ticking another step moves the log time, unticking keeps it', () async {
    final Env env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.db.close);
    final Habit habit = await env.habits.createHabit(
      name: 'Evening',
      kind: 'steps',
      steps: const <String>['Dishes', 'Read'],
    );
    Future<String> tick(Set<int> done) async {
      env.clock.advance(const Duration(hours: 1));
      await env.habits.setEntry(
        habitId: habit.id,
        day: '2025-12-22',
        doneSteps: done,
      );
      return (await env.habits.entryOn(habit.id, '2025-12-22'))!.atUtc;
    }

    expect(await tick(<int>{0}), '2025-12-22T10:00:00.000Z');
    expect(await tick(<int>{0, 1}), '2025-12-22T11:00:00.000Z');
    expect(await tick(<int>{0}), '2025-12-22T11:00:00.000Z');
  });
}
