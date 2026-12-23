import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/remote/src/output_parsing.dart'
    show understandInstructions;
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const String planQuestion =
    'What would you like to plan? For example "gym at 6 pm" or '
    '"call Sam at 3 pm".';

void main() {
  late Env env;
  late Answers answers;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 23, 14));
    answers = Answers(
      db: env.db,
      ctx: env.ctx,
      tasks: env.tasks,
      food: env.food,
      money: env.money,
      calendar: env.calendar,
      settings: env.settings,
    );
  });

  tearDown(() => env.close());

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  group('a day answer groups one title', () {
    test('six times of the same title are one item', () async {
      for (final at in <int>[
        10 * 60,
        12 * 60 + 30,
        15 * 60,
        17 * 60 + 30,
        20 * 60,
        22 * 60 + 30,
      ]) {
        await env.tasks.createTask(
          title: 'Eye break: look far away now',
          day: '2026-12-24',
          timeMinutes: at,
        );
      }

      expect(
        await answers.answer(QuestionKind.tomorrow),
        'Tomorrow, Thursday 24 December: Eye break: look far away now at '
        '10:00 am, 12:30 pm, 3:00 pm, 5:30 pm, 8:00 pm and 10:30 pm.',
      );
    });

    test('titles trimmed and in any letter case are one item', () async {
      await env.tasks.createTask(
        title: 'Walk',
        day: '2026-12-24',
        timeMinutes: 9 * 60,
      );
      await env.tasks.createTask(
        title: '  walk  ',
        day: '2026-12-24',
        timeMinutes: 11 * 60,
      );
      await env.tasks.createTask(
        title: 'WALK',
        day: '2026-12-24',
        timeMinutes: 10 * 60,
      );

      expect(
        await answers.answer(QuestionKind.tomorrow),
        'Tomorrow, Thursday 24 December: Walk at 9:00 am, 10:00 am and '
        '11:00 am.',
      );
    });

    test('the same item at the same time is said once', () async {
      for (var i = 0; i < 2; i++) {
        await env.tasks.createTask(
          title: 'Call the bank',
          day: '2026-12-24',
          timeMinutes: 11 * 60,
        );
      }

      expect(
        await answers.answer(QuestionKind.tomorrow),
        'Tomorrow, Thursday 24 December: Call the bank at 11:00 am.',
      );
    });

    test('items are ordered by their first time', () async {
      await env.tasks.createTask(
        title: 'Later',
        day: '2026-12-24',
        timeMinutes: 11 * 60,
      );
      await env.tasks.createTask(
        title: 'Later',
        day: '2026-12-24',
        timeMinutes: 13 * 60,
      );
      await env.tasks.createTask(
        title: 'Early',
        day: '2026-12-24',
        timeMinutes: 12 * 60,
      );
      await env.tasks.createTask(
        title: 'Early',
        day: '2026-12-24',
        timeMinutes: 10 * 60,
      );

      expect(
        await answers.answer(QuestionKind.tomorrow),
        'Tomorrow, Thursday 24 December: Early at 10:00 am and 12:00 pm; '
        'Later at 11:00 am and 1:00 pm.',
      );
    });

    test(
      'items are separated by semicolons when one has several times',
      () async {
        await env.tasks.createTask(
          title: 'Water the fern',
          day: '2026-12-24',
          timeMinutes: 9 * 60,
        );
        await env.tasks.createTask(
          title: 'Water the fern',
          day: '2026-12-24',
          timeMinutes: 10 * 60,
        );
        await env.tasks.createTask(
          title: 'Buy milk',
          day: '2026-12-24',
          timeMinutes: 11 * 60,
        );

        expect(
          await answers.answer(QuestionKind.tomorrow),
          'Tomorrow, Thursday 24 December: Water the fern at 9:00 am and '
          '10:00 am; Buy milk at 11:00 am.',
        );
      },
    );

    test('the limit and its more count grouped items', () async {
      await env.tasks.createTask(
        title: 'Alpha',
        day: '2026-12-24',
        timeMinutes: 8 * 60,
      );
      await env.tasks.createTask(
        title: 'Alpha',
        day: '2026-12-24',
        timeMinutes: 9 * 60,
      );
      for (final (title, at) in <(String, int)>[
        ('Beta', 8 * 60 + 30),
        ('Gamma', 10 * 60),
        ('Delta', 11 * 60),
        ('Epsilon', 12 * 60),
        ('Zeta', 13 * 60),
        ('Eta', 14 * 60),
      ]) {
        await env.tasks.createTask(
          title: title,
          day: '2026-12-24',
          timeMinutes: at,
        );
      }

      expect(
        await answers.answer(QuestionKind.tomorrow),
        'Tomorrow, Thursday 24 December: Alpha at 8:00 am and 9:00 am; '
        'Beta at 8:30 am; Gamma at 10:00 am; Delta at 11:00 am; '
        'Epsilon at 12:00 pm; Zeta at 1:00 pm and 1 more.',
      );
    });
  });

  group('a request to plan without a what', () {
    test('asks what to plan', () {
      for (final phrase in <String>[
        'plan something for today',
        'plan something',
        'plan my day',
        'plan today',
        'plan tomorrow',
        'plan my evening',
        'make a plan for tomorrow',
        'help me plan tomorrow',
        'Plan tomorrow',
      ]) {
        final result = LocalAgent.parse(phrase, DateTime.utc(2026, 12, 23, 14));
        expect(result, isA<NotUnderstood>(), reason: phrase);
        final ask = result as NotUnderstood;
        expect(ask.asks, isTrue, reason: phrase);
        expect(ask.suggestion, planQuestion, reason: phrase);
      }
    });

    test('a request that names its own thing stays a task', () {
      for (final phrase in <String>[
        'plan the trip to the lake tomorrow',
        "plan mom's birthday on friday",
        'plan something nice for mom tomorrow',
      ]) {
        final result = LocalAgent.parse(phrase, DateTime.utc(2026, 12, 23, 14));
        expect(result, isA<AddTask>(), reason: phrase);
      }
    });

    test(
      'without a key the question is the whole answer and nothing saves',
      () async {
        final ai = FakeAi();
        final rig = Rig(env, transport: ai.transport);

        await rig.engine.send('plan something for today');

        expect(ai.requests, isEmpty);
        expect(await tasks(), isEmpty);
        expect(textsOf(await rig.chat()), <String>[planQuestion]);
      },
    );

    test(
      'when the service fails the question is still the whole answer',
      () async {
        final ai = FakeAi()..script.add('offline');
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send('plan something for today');

        expect(ai.requests, hasLength(1));
        expect(await tasks(), isEmpty);
        final texts = textsOf(await rig.chat());
        expect(texts, <String>[planQuestion]);
        expect(texts.where((String t) => t.contains('AI')), isEmpty);
      },
    );

    test('with a key the service is asked and answers the question', () async {
      const reply = 'You are free from 10 am. Shall I add a walk at 10 am?';
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([aiAction(action: 'question')], answer: reply),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('plan my day');

      expect(ai.requests, hasLength(1));
      expect(await tasks(), isEmpty);
      expect(textsOf(await rig.chat()), contains(reply));
    });
  });

  test('the AI instructions treat an empty plan request as a question', () {
    expect(
      understandInstructions,
      contains(
        'A request to plan a day without saying what to plan is a question',
      ),
    );
    expect(
      understandInstructions,
      contains('never add a task called "Plan something"'),
    );
  });
}
