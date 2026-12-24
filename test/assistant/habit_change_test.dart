import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart';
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
    List<String> steps = const <String>['Buy beans', 'Grind'],
  }) => env.habits.createHabit(
    name: name,
    kind: 'count',
    goal: goal,
    unit: unit,
    atMost: atMost,
    note: note,
    weekdays: const {0, 2, 4},
    reminderMinutes: 8 * 60,
    reminderEveryMinutes: 60,
    reminderUntilMinutes: 22 * 60,
    timeZone: 'Asia/Kathmandu',
    gapNudge: true,
    steps: steps,
  );

  Future<Habit> habitById(String id) =>
      (env.db.select(env.db.habits)..where((h) => h.id.equals(id))).getSingle();

  Future<List<HabitStep>> stepsOf(String id) =>
      (env.db.select(env.db.habitSteps)
            ..where((s) => s.habitId.equals(id))
            ..orderBy([(s) => OrderingTerm.asc(s.position)]))
          .get();

  Future<HabitEntry?> entryOf(String id) =>
      env.habits.entryOn(id, '2025-12-22');

  test(
    'a change_habit keeps every other column, the steps and the entries',
    () async {
      final Habit before = await seed();
      await env.habits.setEntry(
        habitId: before.id,
        day: '2025-12-22',
        value: 3,
      );
      final List<HabitStep> stepsBefore = await stepsOf(before.id);
      final HabitEntry entryBefore = (await entryOf(before.id))!;

      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'change_habit',
                habit: 'Coffee',
                goal: 4,
                habitNote: 'new note',
              ),
            ], answer: 'Updated Coffee.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('update my coffee habit');

      final Habit after = await habitById(before.id);
      expect(after.goal, 4);
      expect(after.note, 'new note');
      expect(after.name, before.name);
      expect(after.kind, before.kind);
      expect(after.unit, before.unit);
      expect(after.weekdays, before.weekdays);
      expect(after.reminderMinutes, before.reminderMinutes);
      expect(after.timeZone, before.timeZone);
      expect(after.reminderEveryMinutes, before.reminderEveryMinutes);
      expect(after.reminderUntilMinutes, before.reminderUntilMinutes);
      expect(after.auto, before.auto);
      expect(after.atMost, before.atMost);
      expect(after.gapNudge, before.gapNudge);
      expect(after.source, before.source);
      expect(after.createdAtUtc, before.createdAtUtc);

      final List<HabitStep> stepsAfter = await stepsOf(before.id);
      expect(
        stepsAfter.map((HabitStep s) => (s.position, s.body)).toList(),
        stepsBefore.map((HabitStep s) => (s.position, s.body)).toList(),
      );
      final HabitEntry entryAfter = (await entryOf(before.id))!;
      expect(entryAfter.value, entryBefore.value);
      expect(entryAfter.doneSteps, entryBefore.doneSteps);
      expect(entryAfter.atUtc, entryBefore.atUtc);
    },
  );

  test('Undo puts the changed habit back as it was', () async {
    final Habit before = await seed();
    await env.habits.setEntry(habitId: before.id, day: '2025-12-22', value: 3);
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'change_habit',
              habit: 'Coffee',
              goal: 4,
              habitNote: 'new note',
            ),
          ], answer: 'Updated Coffee.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('update my coffee habit');
    final card = lastCard(await rig.chat());
    expect(card.canUndo, isTrue);

    expect(await rig.engine.undo(card.id), UndoAnswer.done);

    final Habit restored = await habitById(before.id);
    expect(restored.goal, before.goal);
    expect(restored.note, before.note);
    expect(restored.atMost, before.atMost);
    expect(restored.reminderMinutes, before.reminderMinutes);
    expect(restored.reminderEveryMinutes, before.reminderEveryMinutes);
    expect(restored.updatedAtUtc, before.updatedAtUtc);
    expect((await entryOf(before.id))!.value, 3);
  });

  test('with asking on, nothing changes before the OK and the card survives '
      'a restart', () async {
    final Habit before = await seed();
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'change_habit', habit: 'Coffee', goal: 3),
          ], answer: 'Updated Coffee.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('update my coffee habit');

    expect((await habitById(before.id)).goal, before.goal);
    final CardEntry asking = lastCard(await rig.chat());
    expect(asking.state, CardState.asking);
    expect(asking.detail, 'At most 3 cups');

    rig.restart();
    final CardEntry reloaded = lastCard(await rig.chat());
    expect(reloaded.state, CardState.asking);
    expect(reloaded.detail, 'At most 3 cups');

    await rig.engine.confirm(reloaded.id);

    final Habit after = await habitById(before.id);
    expect(after.goal, 3);
    expect(after.atMost, isTrue);
    expect(lastCard(await rig.chat()).state, CardState.added);
  });

  test('removing a limit shows the goal, not "No limit"', () async {
    final Habit before = await seed(name: 'Water', goal: 8, unit: 'glasses');
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'change_habit',
              habit: 'Water',
              atMostChange: 'at_least',
            ),
          ], answer: 'Updated Water.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('remove the limit on water');

    expect(lastCard(await rig.chat()).detail, 'Goal 8 glasses');
    final Habit after = await habitById(before.id);
    expect(after.goal, 8);
    expect(after.atMost, isFalse);
  });
}
