import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() async {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    final Habit coffee = await env.habits.createHabit(
      name: 'Coffee',
      kind: 'count',
      goal: 2,
      unit: 'cups',
      atMost: true,
    );
    final Habit water = await env.habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 22 * 60,
    );
    await env.habits.setEntry(habitId: coffee.id, day: '2025-12-22', value: 4);
    env.clock.now = DateTime.utc(2025, 12, 22, 11);
    await env.habits.setEntry(habitId: water.id, day: '2025-12-22', value: 3);
    env.clock.now = DateTime.utc(2025, 12, 22, 14);
  });

  tearDown(() => env.close());

  test(
    'counts, limits and the last log are answered from saved rows',
    () async {
      final rig = Rig(env);

      await rig.engine.send('how many coffees today');
      expect(
        textsOf(await rig.chat()),
        contains('Coffee: 4 cups today, limit at most 2 cups.'),
      );

      await rig.engine.send('am I over my coffee limit');
      expect(
        textsOf(await rig.chat()),
        contains(
          'Yes. Coffee is over its limit: 4 cups today, at most 2 cups.',
        ),
      );

      await rig.engine.send('how is my water habit going');
      expect(
        textsOf(await rig.chat()),
        contains('Water: 3 of 8 glasses today. Last logged 3 hours ago.'),
      );

      await rig.engine.send('how much water have I had');
      expect(
        textsOf(await rig.chat()),
        contains(
          'Water: 3 glasses today, goal 8 glasses. Last logged 3 hours ago.',
        ),
      );
    },
  );

  test('a question never changes data', () async {
    final rig = Rig(env);
    final List<Habit> habitsBefore = await env.db.select(env.db.habits).get();
    final List<HabitEntry> entriesBefore = await env.db
        .select(env.db.habitEntries)
        .get();
    final int changesBefore =
        (await env.db.select(env.db.changeLogs).get()).length;

    await rig.engine.send('how many coffees today');
    await rig.engine.send('how much water have I had');
    await rig.engine.send('how is my coffee habit going');
    await rig.engine.send('am I over my coffee limit');

    expect(await env.db.select(env.db.habits).get(), habitsBefore);
    expect(await env.db.select(env.db.habitEntries).get(), entriesBefore);
    expect(
      (await env.db.select(env.db.changeLogs).get()).length,
      changesBefore,
    );
  });
}
