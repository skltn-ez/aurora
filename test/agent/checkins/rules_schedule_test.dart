import 'package:aurora/agent/checkins/checkins.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Creates a one-off timed task. Returns its id.
Future<String> task(Env env, String title, String day, int minutes) async =>
    (await env.tasks.createTask(
      title: title,
      day: day,
      timeMinutes: minutes,
    )).id;

List<SuggestionCandidate> keyed(List<SuggestionCandidate> all, String prefix) =>
    [
      for (final c in all)
        if (c.key.startsWith(prefix)) c,
    ];

void main() {
  group('slipping tasks', () {
    test('two missed 9 am tasks suggest moving the next 9 am task', () async {
      final env = envAt();
      addTearDown(env.close);
      await task(env, 'Call bank', '2025-12-20', 540);
      await task(env, 'Pay tax form', '2025-12-21', 545);
      final next = await task(env, 'Dentist', '2025-12-23', 540);

      final found = keyed(await candidatesAt(env, kNow), 'slip:');
      expect(found, hasLength(1));
      expect(found.single.key, 'slip:$next');
      final action = found.single.action as MoveTasks;
      expect(action.moves.single.toTime, 540 + 120);
      expect(action.moves.single.fromTime, 540);
    });

    test('one missed task is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await task(env, 'Call bank', '2025-12-21', 540);
      await task(env, 'Dentist', '2025-12-23', 540);

      expect(keyed(await candidatesAt(env, kNow), 'slip:'), isEmpty);
    });

    test('misses at different hours do not add up', () async {
      final env = envAt();
      addTearDown(env.close);
      await task(env, 'Call bank', '2025-12-20', 540);
      await task(env, 'Walk dog', '2025-12-21', 600);
      await task(env, 'Dentist', '2025-12-23', 540);

      expect(keyed(await candidatesAt(env, kNow), 'slip:'), isEmpty);
    });

    test('done tasks are not misses', () async {
      final env = envAt();
      addTearDown(env.close);
      final a = await task(env, 'Call bank', '2025-12-20', 540);
      final b = await task(env, 'Pay tax', '2025-12-21', 540);
      await env.tasks.setDone(a, '2025-12-20', true);
      await env.tasks.setDone(b, '2025-12-21', true);
      await task(env, 'Dentist', '2025-12-23', 540);

      expect(keyed(await candidatesAt(env, kNow), 'slip:'), isEmpty);
    });

    test('two moves away from 9 am count as slips', () async {
      final env = envAt();
      addTearDown(env.close);
      final x = await env.tasks.createTask(
        title: 'Gym kit',
        day: '2025-12-23',
        timeMinutes: 540,
      );
      final y = await env.tasks.createTask(
        title: 'Post letter',
        day: '2025-12-24',
        timeMinutes: 540,
      );
      await task(env, 'Dentist', '2025-12-26', 540);
      await env.tasks.updateTask(x.copyWith(timeMinutes: const Value(600)));
      await env.tasks.updateTask(y.copyWith(timeMinutes: const Value(600)));

      final found = keyed(await candidatesAt(env, kNow), 'slip:');
      expect(found, hasLength(1));
    });

    test('an empty database gives no suggestions', () async {
      final env = envAt();
      addTearDown(env.close);
      expect(await candidatesAt(env, kNow), isEmpty);
    });
  });

  group('habit at another time', () {
    Future<String> habitWithHistory(
      Env env, {
      required List<String> doneDays,
      int? reminder = 540,
      int doneHour = 19,
    }) async {
      env.clock.now = atDay('2025-11-30', 9);
      final habit = await env.habits.createHabit(
        name: 'Gym',
        kind: 'check',
        reminderMinutes: reminder,
      );
      for (final day in doneDays) {
        env.clock.now = atDay(day, doneHour);
        await env.habits.setEntry(habitId: habit.id, day: day, value: 1);
      }
      env.clock.now = kNow;
      return habit.id;
    }

    test('three planned days missed in a row suggest the usual time', () async {
      final env = envAt();
      addTearDown(env.close);
      final id = await habitWithHistory(
        env,
        doneDays: [
          for (var d = 1; d <= 10; d++)
            '2025-12-${d.toString().padLeft(2, '0')}',
        ],
      );

      final found = keyed(await candidatesAt(env, kNow), 'habit-time:');
      expect(found, hasLength(1));
      final action = found.single.action as SetHabitReminder;
      expect(action.habitId, id);
      expect(action.from, 540);
      expect(action.to, 19 * 60);
    });

    test('two missed days then a done day is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await habitWithHistory(
        env,
        doneDays: [
          for (var d = 1; d <= 10; d++)
            '2025-12-${d.toString().padLeft(2, '0')}',
          '2025-12-21',
        ],
      );
      expect(keyed(await candidatesAt(env, kNow), 'habit-time:'), isEmpty);
    });

    test('a usual time close to the reminder is left alone', () async {
      final env = envAt();
      addTearDown(env.close);
      await habitWithHistory(
        env,
        doneDays: [
          for (var d = 1; d <= 10; d++)
            '2025-12-${d.toString().padLeft(2, '0')}',
        ],
        reminder: 19 * 60 + 10,
      );
      expect(keyed(await candidatesAt(env, kNow), 'habit-time:'), isEmpty);
    });

    test('fewer than three completions gives nothing', () async {
      final env = envAt();
      addTearDown(env.close);
      await habitWithHistory(env, doneDays: ['2025-12-01', '2025-12-02']);
      expect(keyed(await candidatesAt(env, kNow), 'habit-time:'), isEmpty);
    });
  });

  group('crowded tomorrow', () {
    test('seven timed things tomorrow suggest a look', () async {
      final env = envAt();
      addTearDown(env.close);
      for (var i = 0; i < 7; i++) {
        await task(env, 'Thing $i', '2025-12-23', 480 + i * 30);
      }
      final found = keyed(await candidatesAt(env, kNow), 'crowded:');
      expect(found, hasLength(1));
      expect(found.single.sentence, 'Tomorrow has 7 timed things.');
    });

    test('six timed things tomorrow is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      for (var i = 0; i < 6; i++) {
        await task(env, 'Thing $i', '2025-12-23', 480 + i * 30);
      }
      expect(keyed(await candidatesAt(env, kNow), 'crowded:'), isEmpty);
    });
  });

  group('plan mornings', () {
    Future<void> finished(Env env, int count, int morningCount) async {
      for (var i = 0; i < count; i++) {
        final minute = i < morningCount ? 540 : 900;
        final id = await task(env, 'Done $i', '2025-12-${10 + i}', minute);
        await env.tasks.setDone(id, '2025-12-${10 + i}', true);
      }
    }

    Future<void> openUntimed(Env env) async {
      for (var i = 0; i < 3; i++) {
        await env.tasks.createTask(title: 'Open $i', day: '2025-12-2${3 + i}');
      }
    }

    test(
      'mostly-morning work with three open tasks suggests planning',
      () async {
        final env = envAt();
        addTearDown(env.close);
        await finished(env, 10, 8);
        await openUntimed(env);

        final found = keyed(await candidatesAt(env, kNow), 'mornings:');
        expect(found, hasLength(1));
        final action = found.single.action as PlanMornings;
        expect(action.moves, hasLength(3));
        expect(action.moves.every((m) => m.toTime == 540), isTrue);
      },
    );

    test('nine finished tasks is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await finished(env, 9, 9);
      await openUntimed(env);
      expect(keyed(await candidatesAt(env, kNow), 'mornings:'), isEmpty);
    });

    test('an even split is under the morning share', () async {
      final env = envAt();
      addTearDown(env.close);
      await finished(env, 10, 5);
      await openUntimed(env);
      expect(keyed(await candidatesAt(env, kNow), 'mornings:'), isEmpty);
    });
  });
}
