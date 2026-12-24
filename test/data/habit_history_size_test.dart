import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<List<ChangeLog>> _habitLogs(AuroraDatabase db) =>
    (db.select(db.changeLogs)
          ..where((c) => c.kind.equals('habit'))
          ..orderBy([(c) => OrderingTerm.asc(c.seq)]))
        .get();

void main() {
  test(
    '200 days of compact logs export small, restore, and stay even',
    () async {
      final env = Env(now: DateTime.utc(2025, 1, 1, 9));
      addTearDown(env.close);
      final habit = await env.habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        unit: 'glasses',
      );
      final start = DateTime.utc(2025, 1, 1);
      for (var d = 0; d < 200; d++) {
        final day = dayKey(start.add(Duration(days: d)));
        for (var n = 0; n < 8; n++) {
          await env.habits.adjustCount(habit.id, day, 1);
        }
      }

      final String json = await env.export.exportJson();
      expect(utf8.encode(json).length, lessThan(5 * 1024 * 1024));

      final logs = await _habitLogs(env.db);
      final compact = logs
          .where((l) => (l.beforeState ?? '').contains('"entriesDay"'))
          .toList();
      expect(compact, hasLength(1600));
      int size(ChangeLog row) =>
          (row.beforeState?.length ?? 0) + (row.afterState?.length ?? 0);
      final first = size(compact.first);
      final last = size(compact.last);
      expect(last, greaterThan(first ~/ 2));
      expect(last, lessThan(first * 2));

      final restored = AuroraDatabase.memory();
      addTearDown(restored.close);
      await RestoreService(restored).restore(json);
      final entries = await restored.select(restored.habitEntries).get();
      expect(entries, hasLength(200));
      expect(entries.every((e) => e.value == 8), isTrue);
    },
  );

  test(
    'a compact undo restores one day and keeps other days and steps',
    () async {
      final env = Env(now: DateTime.utc(2025, 12, 22, 9));
      addTearDown(env.close);
      final habit = await env.habits.createHabit(
        name: 'Routine',
        kind: 'steps',
        steps: const ['Stretch', 'Walk', 'Read'],
      );
      const day1 = '2025-12-20';
      const day2 = '2025-12-21';
      await env.habits.setEntry(
        habitId: habit.id,
        day: day1,
        doneSteps: const {0},
      );
      await env.habits.setEntry(
        habitId: habit.id,
        day: day2,
        doneSteps: const {1, 2},
      );
      await env.habits.toggleStep(habit.id, day1, 1);
      final log = (await _habitLogs(env.db)).last;
      expect(jsonDecode(log.afterState!), contains('habit:${habit.id}'));

      final result = await env.history.undo(log.id);
      expect(result, isA<UndoApplied>());

      final restored = await env.habits.entryOn(habit.id, day1);
      expect(restored?.doneSteps, '0');
      final other = await env.habits.entryOn(habit.id, day2);
      expect(other?.doneSteps, '1,2');
      final steps = await (env.db.select(
        env.db.habitSteps,
      )..where((s) => s.habitId.equals(habit.id))).get();
      expect(steps.map((s) => s.body).toList(), ['Stretch', 'Walk', 'Read']);

      final redo = await env.history.undo((result as UndoApplied).changeId);
      expect(redo, isA<UndoApplied>());
      expect((await env.habits.entryOn(habit.id, day1))?.doneSteps, '0,1');
      expect((await env.habits.entryOn(habit.id, day2))?.doneSteps, '1,2');
    },
  );

  test('undoing a log still works after logging another day', () async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    final habit = await env.habits.createHabit(name: 'Water', kind: 'count');
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-20', value: 1);
    final first = (await _habitLogs(env.db)).last;
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-21', value: 2);

    final result = await env.history.undo(first.id);
    expect(result, isA<UndoApplied>());
    expect(await env.habits.entryOn(habit.id, '2025-12-20'), isNull);
    expect((await env.habits.entryOn(habit.id, '2025-12-21'))?.value, 2);
  });

  test('undoing a log conflicts after a second log on the same day', () async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    final habit = await env.habits.createHabit(name: 'Water', kind: 'count');
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-20', value: 1);
    final first = (await _habitLogs(env.db)).last;
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-20', value: 2);

    expect(await env.history.undo(first.id), isA<UndoConflict>());
    expect((await env.habits.entryOn(habit.id, '2025-12-20'))?.value, 2);
  });

  test('undoing a compact log conflicts when the habit was deleted', () async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    final habit = await env.habits.createHabit(name: 'Water', kind: 'count');
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-20', value: 1);
    final log = (await _habitLogs(env.db)).last;
    await env.habits.deleteHabit(habit.id);

    expect(await env.history.undo(log.id), isA<UndoConflict>());
  });

  test('a full-snapshot row written the old way still undoes', () async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    final habit = await env.habits.createHabit(
      name: 'Routine',
      kind: 'steps',
      steps: const ['Stretch', 'Read'],
    );
    const day1 = '2025-12-20';
    const day2 = '2025-12-21';
    await env.habits.setEntry(
      habitId: habit.id,
      day: day1,
      doneSteps: const {0},
    );
    await env.habits.setEntry(
      habitId: habit.id,
      day: day2,
      doneSteps: const {1},
    );

    final snaps = Snapshots(env.db);
    final before = await snaps.habit(habit.id);
    await env.habits.setEntry(
      habitId: habit.id,
      day: day1,
      doneSteps: const {0, 1},
    );
    final after = await snaps.habit(habit.id);
    final logId = await ChangeRecorder(env.db, env.ctx).record(
      who: 'user',
      kind: 'habit',
      summary: 'Old-style full log',
      before: {'habit:${habit.id}': before},
      after: {'habit:${habit.id}': after},
    );

    expect(await env.history.undo(logId), isA<UndoApplied>());
    expect((await env.habits.entryOn(habit.id, day1))?.doneSteps, '0');
    expect((await env.habits.entryOn(habit.id, day2))?.doneSteps, '1');
    expect((await env.db.select(env.db.habitSteps).get()).map((s) => s.body), [
      'Stretch',
      'Read',
    ]);
  });
}
