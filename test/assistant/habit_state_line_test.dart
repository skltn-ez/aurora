import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/habit_state.dart';
import 'package:aurora/assistant/request.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<Habit> add(
    String name, {
    String kind = 'count',
    int? goal,
    String? unit,
    bool atMost = false,
    String note = '',
    int? reminderMinutes,
    int? reminderEveryMinutes,
    int? reminderUntilMinutes,
    Set<int> weekdays = const {0, 1, 2, 3, 4, 5, 6},
  }) => env.habits.createHabit(
    name: name,
    kind: kind,
    goal: goal,
    unit: unit,
    atMost: atMost,
    note: note,
    weekdays: weekdays,
    reminderMinutes: reminderMinutes,
    reminderEveryMinutes: reminderEveryMinutes,
    reminderUntilMinutes: reminderUntilMinutes,
  );

  test(
    'a limit habit line has its limit, count, over amount, clock and note',
    () async {
      final Habit coffee = await add(
        'Coffee',
        goal: 2,
        unit: 'cups',
        atMost: true,
        note: 'cut my caffeine to 2 cups a day',
      );
      env.clock.now = DateTime.utc(2025, 12, 22, 14, 10);
      await env.habits.setEntry(
        habitId: coffee.id,
        day: '2025-12-22',
        value: 4,
      );

      final String line = habitStateLine(
        habit: coffee,
        entry: await env.habits.entryOn(coffee.id, '2025-12-22'),
        stepCount: 0,
        plannedToday: true,
        ctx: env.ctx,
      );

      expect(
        line,
        'Coffee: at most 2 cups a day, 4 today, 2 over, last logged 14:10. '
        'Note: "cut my caffeine to 2 cups a day"',
      );
    },
  );

  test(
    'a goal habit line has its goal, repeating reminder, count and clock',
    () async {
      final Habit water = await add(
        'Water',
        goal: 8,
        unit: 'glasses',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      env.clock.now = DateTime.utc(2025, 12, 22, 11, 20);
      await env.habits.setEntry(habitId: water.id, day: '2025-12-22', value: 3);

      final String line = habitStateLine(
        habit: water,
        entry: await env.habits.entryOn(water.id, '2025-12-22'),
        stepCount: 0,
        plannedToday: true,
        ctx: env.ctx,
      );

      expect(
        line,
        'Water: 8 glasses a day, every hour 08:00 to 22:00, 3 today, '
        'last logged 11:20',
      );
    },
  );

  test('a done yes or no habit says done today', () async {
    final Habit meditate = await add('Meditate', kind: 'check');
    await env.habits.setEntry(
      habitId: meditate.id,
      day: '2025-12-22',
      value: 1,
    );

    final String line = habitStateLine(
      habit: meditate,
      entry: await env.habits.entryOn(meditate.id, '2025-12-22'),
      stepCount: 0,
      plannedToday: true,
      ctx: env.ctx,
    );

    expect(line, 'Meditate: done today');
  });

  test('a habit not done and not planned today says both', () async {
    final Habit stretch = await add(
      'Stretch',
      kind: 'check',
      weekdays: const {1},
    );

    final String line = habitStateLine(
      habit: stretch,
      entry: null,
      stepCount: 0,
      plannedToday: false,
      ctx: env.ctx,
    );

    expect(line, 'Stretch: not done today, not planned today');
  });

  test('a 200 character note is cut to 100 in the line', () async {
    final String longNote = 'n' * 200;
    final Habit coffee = await add(
      'Coffee',
      goal: 2,
      unit: 'cups',
      atMost: true,
      note: longNote,
    );

    final String line = habitStateLine(
      habit: coffee,
      entry: null,
      stepCount: 0,
      plannedToday: true,
      ctx: env.ctx,
    );

    expect(line, contains('Note: "${'n' * 100}"'));
    expect(line, isNot(contains('n' * 101)));
    expect(aiNoteMax, 100);
  });

  test('a line never passes 260 and the state is never cut', () async {
    final Habit long = await add(
      'A' * 80,
      goal: 2,
      unit: 'cups',
      atMost: true,
      note: 'n' * 200,
    );
    env.clock.now = DateTime.utc(2025, 12, 22, 14, 10);
    await env.habits.setEntry(habitId: long.id, day: '2025-12-22', value: 4);

    final String line = habitStateLine(
      habit: long,
      entry: await env.habits.entryOn(long.id, '2025-12-22'),
      stepCount: 0,
      plannedToday: true,
      ctx: env.ctx,
    );

    expect(line.length, lessThanOrEqualTo(aiHabitLineMax));
    expect(line.length, lessThanOrEqualTo(260));
    expect(line, contains(': at most 2 cups a day, 4 today, 2 over'));
    expect(line, endsWith('"'));
  });

  test('the request has both the state lines and the bare names', () async {
    await add(
      'Coffee',
      goal: 2,
      unit: 'cups',
      atMost: true,
      note: 'cut my caffeine',
    );

    final request = await RequestBuilder(
      db: env.db,
      ctx: env.ctx,
      tasks: env.tasks,
      memory: env.memory,
      settings: env.settings,
      money: env.money,
    ).build('how much coffee is too much');

    expect(request.data.habits, contains('Coffee'));
    expect(request.data.habitLines, hasLength(1));
    expect(
      request.data.habitLines.single,
      startsWith('Coffee: at most 2 cups a day'),
    );
    expect(understandPrompt(request), contains(request.data.habitLines.single));
  });
}
