import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/assistant/planner.dart';
import 'package:aurora/assistant/runner.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  group('categories', () {
    test('a name that matches a category goes to it', () async {
      final rig = Rig(env);

      await rig.engine.send('spent 300 on groceries');

      final tx = (await env.db.select(env.db.transactions).get()).single;
      final groceries = (await env.money.categories()).firstWhere(
        (Category c) => c.name == 'Groceries',
      );
      expect(tx.categoryId, groceries.id);
    });

    test('an unknown name with no expense Other goes uncategorised', () async {
      final rig = Rig(env);

      await rig.engine.send('spent 300 on quartz');

      final tx = (await env.db.select(env.db.transactions).get()).single;
      expect(tx.categoryId, isNull);
    });

    test('an unknown name goes to the expense Other when it exists', () async {
      final other = await env.money.createCategory(
        name: 'Other',
        kind: 'expense',
      );
      final rig = Rig(env);

      await rig.engine.send('spent 300 on quartz');

      final tx = (await env.db.select(env.db.transactions).get()).single;
      expect(tx.categoryId, other.id);
    });
  });

  test('a weekly repeat on two days writes one row per weekday', () async {
    final rig = Rig(env);

    await rig.engine.send(
      'remind me every monday and wednesday to water plants',
    );

    final rows = await env.db.select(env.db.tasks).get();
    expect(rows, hasLength(2));
    expect(rows.map((Task t) => DateTime.parse(t.day).weekday).toSet(), {
      DateTime.monday,
      DateTime.wednesday,
    });
    expect(rows.every((Task t) => t.title == 'Water plants'), isTrue);
  });

  test('a service "remember" asks first and saves only after Add it', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'remember_fact',
              fact: 'Works nights on Fridays',
              factTopic: 'routine',
            ),
          ], answer: 'Noted.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    await env.settings.setBool(SettingKeys.useMemory, true);

    await rig.engine.send('tell me something I should know about my week');

    final card = lastCard(await rig.chat());
    expect(card.kind, CardKind.memory);
    expect(card.state, CardState.asking);
    expect(await env.memory.factsForRequest(limit: 5), isEmpty);

    await rig.engine.confirm(card.id);
    expect(await env.memory.factsForRequest(limit: 5), hasLength(1));
  });

  test('clearChat drops the undo handles', () async {
    final rig = Rig(env);
    await rig.engine.send('remind me to call mum at 6');
    final card = lastCard(await rig.chat());
    expect(card.canUndo, isTrue);

    await rig.engine.clearChat();
    expect(await rig.engine.undo(card.id), UndoAnswer.gone);
    expect(await env.db.select(env.db.tasks).get(), hasLength(1));
  });

  test('ten questions write nothing outside the chat', () async {
    final rig = Rig(env);
    await env.tasks.createTask(
      title: 'call mum',
      day: '2025-12-22',
      timeMinutes: 1080,
    );
    await rig.engine.send('remind me to buy bread');
    final before = await rowCounts(env.db);
    final chatBefore = (await rig.rows()).length;

    const questions = [
      'what is next',
      'what is on today',
      'how much food is left',
      'how much budget is left this month',
      'how was my week',
      'what do you know about me',
      'what is next',
      'what is on today',
      'how much food is left',
      'how was my week',
    ];
    for (final q in questions) {
      await rig.engine.send(q);
    }

    final after = await rowCounts(env.db);
    for (final table in before.keys) {
      if (table == 'chat_messages') continue;
      expect(after[table], before[table], reason: table);
    }
    expect((await rig.rows()).length, chatBefore + questions.length * 2);
  });
  group('shift', () {
    // The parser does not produce shifts yet, so the planner and runner get
    // a ChangeTask with shiftMinutes set directly.
    Future<List<Step>> shiftSteps(String words, int minutes) {
      final planner = Planner(
        db: env.db,
        ctx: env.ctx,
        tasks: env.tasks,
        habits: env.habits,
        food: env.food,
        money: env.money,
        wishes: env.wishes,
        memory: env.memory,
        calendar: env.calendar,
        answers: Answers(
          db: env.db,
          ctx: env.ctx,
          tasks: env.tasks,
          food: env.food,
          money: env.money,
          calendar: env.calendar,
          settings: env.settings,
        ),
        currency: 'Rs',
        groups: env.groups,
      );
      return planner.plan(ChangeTask(words: words, shiftMinutes: minutes));
    }

    Future<void> apply(List<Step> steps) async {
      final runner = ActionRunner(
        db: env.db,
        ctx: env.ctx,
        history: env.history,
        tasks: env.tasks,
        habits: env.habits,
        food: env.food,
        money: env.money,
        wishes: env.wishes,
        memory: env.memory,
        groups: env.groups,
      );
      final act = steps.single as ActStep;
      await runner.run(act.action);
    }

    test('a timed task moves later by the shift', () async {
      await env.tasks.createTask(
        title: 'call mum',
        day: '2025-12-22',
        timeMinutes: 1080,
      );

      await apply(await shiftSteps('call mum', 60));

      final task = (await env.db.select(env.db.tasks).get()).single;
      expect(task.timeMinutes, 1140);
      expect(task.day, '2025-12-22');
    });

    test('a shift past midnight moves the day too', () async {
      await env.tasks.createTask(
        title: 'late call',
        day: '2025-12-22',
        timeMinutes: 1410,
      );

      await apply(await shiftSteps('late call', 60));

      final task = (await env.db.select(env.db.tasks).get()).single;
      expect(task.timeMinutes, 30);
      expect(task.day, '2025-12-23');
    });

    test('a task without a time gives a sentence and no change', () async {
      await env.tasks.createTask(title: 'water plants', day: '2025-12-22');

      final steps = await shiftSteps('water plants', 60);

      expect(steps.single, isA<SayStep>());
      expect((steps.single as SayStep).text, contains('has no time to move'));
      final task = (await env.db.select(env.db.tasks).get()).single;
      expect(task.timeMinutes, isNull);
      expect(task.day, '2025-12-22');
    });
  });
}
