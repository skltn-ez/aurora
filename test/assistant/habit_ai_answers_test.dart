import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<Habit>> habits() => env.db.select(env.db.habits).get();

  Future<Habit> seed({
    String name = 'Coffee',
    String kind = 'count',
    int? goal = 2,
    String? unit = 'cups',
    bool atMost = false,
    String note = '',
  }) => env.habits.createHabit(
    name: name,
    kind: kind,
    goal: goal,
    unit: unit,
    atMost: atMost,
    note: note,
  );

  Future<void> sendAction(
    Rig rig,
    FakeAi ai,
    Map<String, Object?> action, {
    String message = 'update my coffee habit',
  }) async {
    ai.script.add(claudeText(understandText([action], answer: 'Updated.')));
    await rig.engine.send(message);
  }

  test('add_habit keeps both the note and the limit', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'add_habit',
              habit: 'Coffee',
              habitKind: 'count',
              goal: 2,
              unit: 'cups',
              repeat: 'daily',
              habitNote: 'cut my caffeine',
              atMost: true,
            ),
          ], answer: 'Added Coffee, at most 2 cups a day.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('Add coffee at most 2 cups a day');

    final Habit habit = (await habits()).single;
    expect(habit.name, 'Coffee');
    expect(habit.kind, 'count');
    expect(habit.goal, 2);
    expect(habit.unit, 'cups');
    expect(habit.note, 'cut my caffeine');
    expect(habit.atMost, isTrue);
  });

  test('a habit note over 200 characters is cut, not refused', () async {
    final String longNote = 'n' * 250;
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'add_habit',
              habit: 'Coffee',
              habitKind: 'count',
              goal: 2,
              unit: 'cups',
              repeat: 'daily',
              habitNote: longNote,
              atMost: true,
            ),
          ], answer: 'Added Coffee.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('Add coffee at most 2 cups a day');

    final Habit habit = (await habits()).single;
    expect(habit.note, 'n' * 200);
  });

  group('change_habit changes one field alone', () {
    test('habit_note', () async {
      await seed(note: '', atMost: false);
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await sendAction(
        rig,
        ai,
        aiAction(
          action: 'change_habit',
          habit: 'Coffee',
          habitNote: 'cut my caffeine',
        ),
      );

      final Habit habit = (await habits()).single;
      expect(habit.note, 'cut my caffeine');
      expect(habit.goal, 2);
      expect(habit.atMost, isFalse);
    });

    test('clear_note', () async {
      await seed(note: 'cut my caffeine');
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await sendAction(
        rig,
        ai,
        aiAction(action: 'change_habit', habit: 'Coffee', clearNote: true),
      );

      final Habit habit = (await habits()).single;
      expect(habit.note, '');
      expect(habit.goal, 2);
    });

    test('goal', () async {
      await seed();
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await sendAction(
        rig,
        ai,
        aiAction(action: 'change_habit', habit: 'Coffee', goal: 4),
      );

      final Habit habit = (await habits()).single;
      expect(habit.goal, 4);
      expect(habit.atMost, isFalse);
      expect(habit.note, '');
    });

    test('at_most_change on', () async {
      await seed();
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await sendAction(
        rig,
        ai,
        aiAction(
          action: 'change_habit',
          habit: 'Coffee',
          atMostChange: 'at_most',
        ),
      );

      final Habit habit = (await habits()).single;
      expect(habit.atMost, isTrue);
      expect(habit.goal, 2);
    });

    test('at_most_change off', () async {
      await seed(goal: 8, unit: 'glasses', atMost: true);
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await sendAction(
        rig,
        ai,
        aiAction(
          action: 'change_habit',
          habit: 'Coffee',
          atMostChange: 'at_least',
        ),
      );

      final Habit habit = (await habits()).single;
      expect(habit.atMost, isFalse);
      expect(habit.goal, 8);
    });
  });

  test('a change_habit that changes nothing is refused', () async {
    await seed(note: 'keep me');
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'change_habit', habit: 'Coffee'),
          ], answer: 'Changed Coffee.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('rework my coffee setup');

    final Habit habit = (await habits()).single;
    expect(habit.note, 'keep me');
    expect(habit.goal, 2);
    expect(cardsOf(await rig.chat()), isEmpty);
  });

  test('old answers without the new fields still work', () async {
    await seed(name: 'Water', goal: 8, unit: 'glasses');
    final Map<String, Object?> oldAdd =
        aiAction(
            action: 'add_habit',
            habit: 'Tea',
            habitKind: 'count',
            goal: 3,
            unit: 'cups',
            repeat: 'daily',
          )
          ..remove('habit_note')
          ..remove('at_most');
    final Map<String, Object?> oldChange =
        aiAction(action: 'change_habit', habit: 'Water', goal: 6)
          ..remove('habit_note')
          ..remove('at_most_change')
          ..remove('clear_note');
    final ai = FakeAi()
      ..script.add(claudeText(understandText([oldAdd], answer: 'Added Tea.')))
      ..script.add(
        claudeText(understandText([oldChange], answer: 'Updated Water.')),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('add tea 3 cups daily');
    await rig.engine.send('update my water habit');

    final List<Habit> saved = await habits();
    final Habit tea = saved.firstWhere((Habit h) => h.name == 'Tea');
    expect(tea.note, '');
    expect(tea.atMost, isFalse);
    final Habit water = saved.firstWhere((Habit h) => h.name == 'Water');
    expect(water.goal, 6);
    expect(water.note, '');
  });

  test(
    'a limit on a yes or no habit is answered and changes nothing',
    () async {
      await seed(name: 'Meditate', kind: 'check', goal: null, unit: null);
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'change_habit',
                habit: 'Meditate',
                goal: 3,
                atMostChange: 'at_most',
              ),
            ], answer: 'Meditate is now a limit.'),
          ),
        )
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'change_habit', habit: 'Meditate', goal: 4),
            ], answer: 'Meditate now has a goal.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('make meditating at most 3 times a day');
      await rig.engine.send('give meditating a goal of four');

      final List<Habit> saved = await habits();
      expect(saved, hasLength(1));
      final Habit meditate = saved.single;
      expect(meditate.kind, 'check');
      expect(meditate.goal, isNull);
      expect(meditate.atMost, isFalse);
      final List<String> shown = textsOf(await rig.chat());
      expect(
        shown.where((String s) => s.contains('must count something first')),
        hasLength(2),
      );
    },
  );

  test('the greedy habit questions no longer win over the AI', () async {
    await seed();
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'question'),
          ], answer: 'How much coffee is too much depends on the person.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('how much coffee is too much');

    expect(ai.requests, hasLength(1));
    expect(
      textsOf(await rig.chat()),
      contains('How much coffee is too much depends on the person.'),
    );
  });

  test(
    'a change_habit card describes a limit and a removed limit correctly',
    () async {
      final Habit coffee = await seed(goal: 2, unit: 'cups', atMost: true);
      await seed(name: 'Water', goal: 8, unit: 'glasses', atMost: true);
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'change_habit', habit: 'Coffee', goal: 3),
            ], answer: 'Updated Coffee.'),
          ),
        )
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

      await rig.engine.send('change coffee goal to 3 cups');
      expect(lastCard(await rig.chat()).detail, 'At most 3 cups');

      await rig.engine.send('remove the limit on water');
      expect(lastCard(await rig.chat()).detail, 'Goal 8 glasses');

      final Habit changed = await (env.db.select(
        env.db.habits,
      )..where((h) => h.id.equals(coffee.id))).getSingle();
      expect(changed.goal, 3);
      expect(changed.atMost, isTrue);
    },
  );
}
