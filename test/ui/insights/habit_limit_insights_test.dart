// Insights counts a limit habit's kept days, so a day within the limit counts
// as kept and a day over it does not.
import 'package:aurora/app_providers.dart';
import 'package:aurora/ui/insights/insights_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a limit day counts only when it is at or under the goal', () async {
    final Env env = Env(now: DateTime.utc(2025, 12, 15, 9));
    addTearDown(env.close);
    final habit = await env.habits.createHabit(
      name: 'Coffee',
      kind: 'count',
      goal: 2,
      unit: 'cups',
      atMost: true,
    );
    final normal = await env.habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
    );
    // Sunday within the limit (kept), Monday over it (not kept).
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-21', value: 2);
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 3);
    await env.habits.setEntry(habitId: normal.id, day: '2025-12-22', value: 8);
    env.clock.now = DateTime.utc(2025, 12, 22, 9);

    final ProviderContainer container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
    );
    addTearDown(container.dispose);
    final ProviderSubscription<AsyncValue<HabitWeek>> sub = container.listen(
      habitWeekProvider,
      (_, _) {},
    );
    addTearDown(sub.close);

    final HabitWeek week = await container.read(habitWeekProvider.future);
    // Sunday the 21st is index 5, today index 6.
    expect(week.done[5], 1);
    expect(week.done[6], 1); // the normal habit only
    expect(week.done[6], isNot(2));
  });
}
