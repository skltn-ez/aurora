import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Answers _answers(Env env) => Answers(
  db: env.db,
  ctx: env.ctx,
  tasks: env.tasks,
  food: env.food,
  money: env.money,
  calendar: env.calendar,
  settings: env.settings,
);

QuestionKind? _kind(String text) {
  final result = LocalAgent.parse(text, DateTime.utc(2025, 12, 22, 9));
  return result is Question ? result.kind : null;
}

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  group('yesterday parser', () {
    test('reads the curly apostrophe of a phone keyboard', () {
      expect(
        _kind('U can\u2019t see yesterday\u2019s logs'),
        QuestionKind.yesterday,
      );
    });

    test('recognises whole-day questions about yesterday', () {
      for (final text in <String>[
        'how was yesterday',
        'how did I do yesterday',
        'what did I do yesterday',
        "yesterday's logs",
        "show yesterday's logs",
        "can you see yesterday's logs",
        "U can't see yesterday's logs",
        'what did I log yesterday',
      ]) {
        expect(_kind(text), QuestionKind.yesterday, reason: text);
      }
    });

    test('keeps the food, spending and logging meanings', () {
      expect(_kind('how much did I spend yesterday'), QuestionKind.budgetLeft);
      final ate = LocalAgent.parse(
        'what did I eat yesterday',
        DateTime.utc(2025, 12, 22, 9),
      );
      expect(ate, isA<ListItems>());
      expect((ate as ListItems).kind, ListKind.meals);
      expect(
        LocalAgent.parse('I ate rice yesterday', DateTime.utc(2025, 12, 22, 9)),
        isA<AddMeal>(),
      );
      expect(
        LocalAgent.parse('spent 200 yesterday', DateTime.utc(2025, 12, 22, 9)),
        isA<AddSpending>(),
      );
    });
  });

  group('consistency parser', () {
    test('recognises consistency questions before the week summary', () {
      for (final text in <String>[
        'how consistent am I',
        'how consistent was I',
        'how consistent have I been this week',
        'am I consistent',
        'my consistency',
        'how are my habits going',
        'my streaks',
      ]) {
        expect(_kind(text), QuestionKind.consistency, reason: text);
      }
    });
  });

  group('yesterday answer', () {
    test('answers every part in lines under the heading', () async {
      env.clock.now = DateTime.utc(2025, 12, 20, 9);
      final water = await env.habits.createHabit(name: 'Water', kind: 'check');
      await env.habits.createHabit(name: 'Reading', kind: 'check');
      await env.habits.setEntry(habitId: water.id, day: '2025-12-21', value: 1);
      env.clock.now = DateTime.utc(2025, 12, 22, 9);

      final milk = await env.tasks.createTask(
        title: 'Buy milk',
        day: '2025-12-21',
      );
      final bank = await env.tasks.createTask(
        title: 'Call the bank',
        day: '2025-12-21',
      );
      await env.tasks.createTask(title: 'Read chapter 2', day: '2025-12-21');
      await env.tasks.createTask(title: 'Walk', day: '2025-12-21');
      await env.tasks.setDone(milk.id, '2025-12-21', true);
      await env.tasks.setDone(bank.id, '2025-12-21', true);

      await env.food.createMeal(
        day: '2025-12-21',
        items: const <MealItemDraft>[
          MealItemDraft(name: 'Rice', kcal: 1000, proteinG: 50),
          MealItemDraft(name: 'Eggs', kcal: 850, proteinG: 40),
        ],
      );
      await env.money.addTransaction(
        day: '2025-12-21',
        kind: 'expense',
        amountMinor: 45000,
      );

      final rig = Rig(env);
      await rig.engine.send('how was yesterday');

      expect(
        textsOf(await rig.chat()),
        contains(
          'Yesterday, Sunday 21 December:\n'
          '- **Habits**: 1 of 2 kept, missed Reading\n'
          '- **Tasks**: 2 of 4 done, left: Read chapter 2 and Walk\n'
          '- **Food**: 1850 kcal\n'
          '- **Spent**: Rs 450',
        ),
      );
    });

    test('says nothing was logged when the day is empty', () async {
      final rig = Rig(env);
      await rig.engine.send('show yesterday\'s logs');

      expect(
        textsOf(await rig.chat()),
        contains('Nothing was logged yesterday, Sunday 21 December.'),
      );
    });

    test(
      'leaves out lines with no data and all-kept habits have no missed',
      () async {
        env.clock.now = DateTime.utc(2025, 12, 20, 9);
        final water = await env.habits.createHabit(
          name: 'Water',
          kind: 'check',
        );
        await env.habits.setEntry(
          habitId: water.id,
          day: '2025-12-21',
          value: 1,
        );
        env.clock.now = DateTime.utc(2025, 12, 22, 9);

        final answer = await _answers(env).answer(QuestionKind.yesterday);

        expect(
          answer,
          'Yesterday, Sunday 21 December:\n- **Habits**: 1 of 1 kept',
        );
      },
    );

    test('a habit begun today is not planned yesterday', () async {
      await env.habits.createHabit(name: 'Water', kind: 'check');

      final answer = await _answers(env).answer(QuestionKind.yesterday);

      expect(answer, 'Nothing was logged yesterday, Sunday 21 December.');
    });

    test('limit habit and check habit both count as kept or missed', () async {
      env.clock.now = DateTime.utc(2025, 12, 20, 9);
      await env.habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
      );
      final tea = await env.habits.createHabit(
        name: 'Tea',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
      );
      await env.habits.setEntry(habitId: tea.id, day: '2025-12-21', value: 3);
      env.clock.now = DateTime.utc(2025, 12, 22, 9);

      final answer = await _answers(env).answer(QuestionKind.yesterday);

      expect(answer, contains('- **Habits**: 1 of 2 kept, missed Tea'));
    });
  });

  group('consistency answer', () {
    test('no habits saved', () async {
      expect(
        await _answers(env).answer(QuestionKind.consistency),
        'No habits are saved yet.',
      );
    });

    test('habits that only started today have nothing to compare', () async {
      await env.habits.createHabit(name: 'Water', kind: 'check');

      expect(
        await _answers(env).answer(QuestionKind.consistency),
        'Your habits only started today, so there is nothing to compare yet.',
      );
    });

    test('orders most kept first with streaks', () async {
      env.clock.now = DateTime.utc(2025, 12, 12, 9);
      final water = await env.habits.createHabit(name: 'Water', kind: 'check');
      final reading = await env.habits.createHabit(
        name: 'Reading',
        kind: 'check',
      );
      await env.habits.createHabit(name: 'Gym', kind: 'check');
      for (final day in <String>[
        '2025-12-16',
        '2025-12-17',
        '2025-12-19',
        '2025-12-20',
        '2025-12-21',
      ]) {
        await env.habits.setEntry(habitId: water.id, day: day, value: 1);
      }
      for (final day in <String>['2025-12-20', '2025-12-21']) {
        await env.habits.setEntry(habitId: reading.id, day: day, value: 1);
      }
      env.clock.now = DateTime.utc(2025, 12, 22, 9);

      final answer = await _answers(env).answer(QuestionKind.consistency);

      expect(
        answer,
        'Last 7 days, not counting today:\n'
        '- **Water**: 5 of 7 days, streak 3\n'
        '- **Reading**: 2 of 7 days, streak 2\n'
        '- **Gym**: 0 of 7 days, streak 0',
      );
    });

    test('shows at most 8 habits and counts the rest', () async {
      env.clock.now = DateTime.utc(2025, 12, 12, 9);
      for (var i = 0; i < 10; i++) {
        final habit = await env.habits.createHabit(
          name: 'Habit $i',
          kind: 'check',
        );
        await env.habits.setEntry(
          habitId: habit.id,
          day: '2025-12-21',
          value: 1,
        );
      }
      env.clock.now = DateTime.utc(2025, 12, 22, 9);

      final rig = Rig(env);
      await rig.engine.send('how consistent am I');

      final answer = textsOf(await rig.chat()).single;
      expect('- And 2 more in Habits', answer.split('\n').last);
      expect(answer.split('\n'), hasLength(10));
    });
  });
}
