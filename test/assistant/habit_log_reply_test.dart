import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<Habit> seed({
    String name = 'Coffee',
    int goal = 2,
    String unit = 'cups',
    bool atMost = true,
    String note = 'cut my caffeine',
  }) => env.habits.createHabit(
    name: name,
    kind: 'count',
    goal: goal,
    unit: unit,
    atMost: atMost,
    note: note,
  );

  Future<HabitEntry?> entryOf(String id) =>
      env.habits.entryOn(id, '2025-12-22');

  Future<void> preLog(Habit habit, int value) =>
      env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: value);

  test('an over-limit log says the saved number and quotes the note', () async {
    final Habit habit = await seed();
    await preLog(habit, 3);
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'log_habit', habit: 'Coffee', amount: 1),
          ], answer: "That's 1 cup today. You wanted at most 2."),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('I had a coffee');

    expect((await entryOf(habit.id))!.value, 4);
    expect(
      textsOf(await rig.chat()),
      contains(
        "That's 4 cups today. You wanted at most 2. \"cut my caffeine\"",
      ),
    );
  });

  test(
    'a log at the limit says the saved number of at most the goal',
    () async {
      final Habit habit = await seed();
      await preLog(habit, 1);
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'log_habit', habit: 'Coffee', amount: 1),
            ], answer: 'Logged.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('I had a coffee');

      expect((await entryOf(habit.id))!.value, 2);
      expect(textsOf(await rig.chat()), contains('2 of at most 2 cups today.'));
    },
  );

  test('with asking on, the limit reply comes after the OK', () async {
    final Habit habit = await seed();
    await preLog(habit, 1);
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'log_habit', habit: 'Coffee', amount: 1),
          ], answer: 'Logged.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('I had a coffee');

    expect((await entryOf(habit.id))!.value, 1);
    expect(
      textsOf(await rig.chat()),
      isNot(contains('2 of at most 2 cups today.')),
    );
    final CardEntry asking = lastCard(await rig.chat());
    expect(asking.state, CardState.asking);

    await rig.engine.confirm(asking.id);

    expect((await entryOf(habit.id))!.value, 2);
    expect(textsOf(await rig.chat()), contains('2 of at most 2 cups today.'));
  });

  test('a normal goal habit gets no limit reply after a log', () async {
    final Habit habit = await seed(atMost: false, note: '');
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'log_habit', habit: 'Coffee', amount: 2),
          ], answer: 'Logged.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('I had a coffee');

    expect((await entryOf(habit.id))!.value, 2);
    final List<String> shown = textsOf(await rig.chat());
    expect(shown, isEmpty);
  });

  test('ticking a limit habit without an amount logs one', () async {
    final Habit habit = await seed();
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'log_habit', habit: 'Coffee', amount: 0),
          ], answer: 'Logged.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('I had a coffee');

    expect((await entryOf(habit.id))!.value, 1);
    expect(textsOf(await rig.chat()), contains('1 of at most 2 cups today.'));
  });
}
