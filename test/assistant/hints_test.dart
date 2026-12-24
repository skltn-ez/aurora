import 'dart:convert';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/hints.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;
  late Rig rig;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    rig = Rig(env);
  });

  tearDown(() => env.close());

  Future<List<String>> hints() => rig.engine.watchHints().first;

  Future<Task> onlyTask() async =>
      (await env.db.select(env.db.tasks).get()).single;

  group('answers to a question', () {
    test('the built-in question lists the tasks it found', () async {
      await env.tasks.createTask(title: 'Read book', day: '2025-12-22');
      await env.tasks.createTask(title: 'Read notes', day: '2025-12-22');

      await rig.engine.send('finish read');

      expect(textsOf(await rig.chat()).last, contains('Read book'));
      expect(await hints(), ['Read book', 'Read notes']);
    });

    test('the simple rules cover yes or no, time and amount', () async {
      final source = HintSource(db: env.db, ctx: env.ctx, tasks: env.tasks);

      expect(await source.forQuestion('Should I add this?'), ['Yes', 'No']);
      expect(await source.forQuestion('What time should I remind you?'), [
        'At 6 pm',
        'Tomorrow morning',
      ]);
      expect(
        await source.forQuestion('Did you mean 10,000 or 10,00,000?'),
        isEmpty,
      );
    });

    test('a service answer keeps the suggestions it sent', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            jsonEncode(<String, Object?>{
              'answer': 'Which task should I finish?',
              'actions': <Object?>[aiAction(action: 'question')],
              'suggestions': <Object?>['Pay rent', 'Call Sam'],
            }),
          ),
        );
      final service = Rig(env, transport: ai.transport);
      await service.saveClaudeKey();

      await service.engine.send('what should I finish first');

      expect(await service.engine.watchHints().first, ['Pay rent', 'Call Sam']);
    });

    test('missing or broken suggestions are read as none', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            jsonEncode(<String, Object?>{
              'answer': 'Which one?',
              'actions': <Object?>[aiAction(action: 'question')],
            }),
          ),
        )
        ..script.add(
          claudeText(
            jsonEncode(<String, Object?>{
              'answer': 'Which one?',
              'actions': <Object?>[aiAction(action: 'question')],
              'suggestions': <Object?>[42],
            }),
          ),
        );
      final service = Rig(env, transport: ai.transport);
      await service.saveClaudeKey();

      await service.engine.send('tell me something');
      expect(
        await service.engine.watchHints().first,
        isNot(contains('Which one?')),
      );
      await service.engine.send('tell me something else');
      expect(textsOf(await service.chat()).last, 'Which one?');
    });
  });

  group('next steps after a card', () {
    test(
      'a reminder more than 30 minutes away can ring 30 min early',
      () async {
        await rig.engine.send('remind me to call the bank at 6 pm');
        expect(await hints(), ['Remind me 30 min early']);

        await rig.engine.send('Remind me 30 min early');

        expect((await onlyTask()).reminderLeadMinutes, 30);
        final change = lastCard(await rig.chat());
        expect(change.canUndo, isTrue);
        expect(await rig.engine.undo(change.id), UndoAnswer.done);
        expect((await onlyTask()).reminderLeadMinutes, 10);
      },
    );

    test('a reminder less than 30 minutes away does not offer early', () async {
      await rig.engine.send('remind me to call the bank at 9:20');

      expect(await hints(), isNot(contains('Remind me 30 min early')));
    });

    test('a task without a time can be set for 6 pm', () async {
      await rig.engine.send('add buy stamps');
      expect(await hints(), ['Set it for 6 pm']);

      await rig.engine.send('Set it for 6 pm');

      expect((await onlyTask()).timeMinutes, 18 * 60);
      final change = lastCard(await rig.chat());
      expect(change.canUndo, isTrue);
      await rig.engine.undo(change.id);
      expect((await onlyTask()).timeMinutes, isNull);
    });

    test('a timer can take 5 more minutes, and Undo takes them back', () async {
      await rig.engine.send('set a 5 minute timer');
      expect(await hints(), ['Add 5 minutes']);

      await rig.engine.send('Add 5 minutes');

      final timers = await TimerRepository(env.db, env.ctx).all();
      expect(timers.single.total, const Duration(minutes: 10));
      final change = lastCard(await rig.chat());
      expect(change.canUndo, isTrue);
      await rig.engine.undo(change.id);
      expect(
        (await TimerRepository(env.db, env.ctx).all()).single.total,
        const Duration(minutes: 5),
      );
    });

    test('an expense can be followed by the money left this month', () async {
      await rig.engine.send('spent 450 on lunch');
      expect(await hints(), ['How much is left this month?']);

      await rig.engine.send('How much is left this month?');

      expect(textsOf(await rig.chat()).last, contains('left this month'));
    });

    test('a meal can be followed by the protein left today', () async {
      await rig.engine.send('I had 2 eggs and toast');
      expect(await hints(), ['How much protein is left?']);

      await rig.engine.send('How much protein is left?');

      expect(textsOf(await rig.chat()).last, contains('protein'));
    });
  });

  group('from the data and the time of day', () {
    test('an unticked habit due today can be marked done', () async {
      await env.habits.createHabit(name: 'Reading', kind: 'check');

      expect(await hints(), contains('Mark Reading done'));
    });

    test('a name that does not fit is replaced, never cut', () async {
      await env.habits.createHabit(
        name: 'Read a very long chapter every day',
        kind: 'check',
      );

      final list = await hints();
      for (final text in list) {
        expect(text.length, lessThanOrEqualTo(40));
        expect(text, isNot(contains('Read a very long')));
      }
      expect(list, contains('Which habits are left?'));
    });

    test('an open task today and a bill are offered', () async {
      await env.tasks.createTask(title: 'Send form', day: '2025-12-22');
      await env.money.addBill(
        title: 'Internet',
        amountMinor: 80000,
        dueDay: '2025-12-24',
      );

      final list = await hints();
      expect(list, contains('What do I have today?'));
      expect(list, contains('What bills are due?'));
    });

    test('the evening offers to plan tomorrow', () async {
      env.clock.now = DateTime.utc(2025, 12, 22, 21);

      expect(await hints(), contains('Plan tomorrow'));
    });

    test('a meal missing at its hour is offered', () async {
      env.clock.now = DateTime.utc(2025, 12, 22, 12);

      expect(await hints(), contains('Log your lunch'));
    });

    test('every data suggestion gets a real answer without AI', () async {
      env.clock.now = DateTime.utc(2025, 12, 22, 12);
      await env.money.addBill(
        title: 'Internet',
        amountMinor: 80000,
        dueDay: '2025-12-23',
      );
      final Rig rig = Rig(env);
      addTearDown(rig.engine.dispose);
      Future<String> ask(String text) async {
        await rig.engine.send(text);
        return textsOf(await rig.chat()).last;
      }

      expect(
        await ask('What bills are due?'),
        'Bills to pay:\n- **Internet**: Rs 800, tomorrow',
      );
      expect(await ask('Log your lunch'), contains('What did you have?'));
      expect(
        await ask('Which habits are left?'),
        'No habits are planned today.',
      );
      expect(
        await ask('Plan tomorrow'),
        contains('What would you like to plan?'),
      );
    });

    test('nothing useful means an empty list', () async {
      env.clock.now = DateTime.utc(2025, 12, 22, 15, 30);

      expect(await hints(), isEmpty);
    });
  });

  group('freshness', () {
    test(
      'a follow-up belongs to its message and goes with the next one',
      () async {
        await rig.engine.send('remind me to call the bank at 6 pm');
        expect(await hints(), ['Remind me 30 min early']);

        await env.chat.addMessage(who: 'me', body: 'hello');

        expect(await hints(), isNot(contains('Remind me 30 min early')));
      },
    );

    test(
      'after a restart an old message does not bring its chips back',
      () async {
        await rig.engine.send('remind me to call the bank at 6 pm');
        expect(await hints(), ['Remind me 30 min early']);

        env.clock.advance(const Duration(minutes: 5));
        rig.restart();
        expect(await hints(), ['Remind me 30 min early']);

        env.clock.advance(const Duration(minutes: 31));
        rig.restart();
        expect(await hints(), isNot(contains('Remind me 30 min early')));
      },
    );
  });
}
