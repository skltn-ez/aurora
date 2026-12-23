import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

/// A sentence the built-in parser reads whole: it never needs a service.
const String understood = 'remind me to call sam at 3 pm';

/// A sentence the built-in parser does not understand.
const String unclear = 'tell me a joke about cats';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  group('the service is asked first', () {
    test('a message the parser reads still asks, and its words alone change '
        'nothing when the parser has a change', () async {
      final ai = FakeAi()
        ..script.add(claudeText(understandText([], answer: 'Sure.')));
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(understood);

      expect(ai.requests, hasLength(1));
      // The parser's card stands, and only the parser's words show.
      expect((await tasks()).map((Task t) => t.title), ['Call sam']);
      expect(textsOf(await rig.chat()), isNot(contains('Sure.')));
    });

    test('a service action wins over what the parser read, without its '
        'words', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'Call Sam',
                day: '2025-12-23',
                time: '07:00',
              ),
            ], answer: 'Added for tomorrow morning.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(understood);

      expect((await tasks()).map((Task t) => t.title), ['Call Sam']);
      expect(
        textsOf(await rig.chat()),
        isNot(contains('Added for tomorrow morning.')),
      );
    });
  });

  group('the parser answers alone', () {
    test('small talk and a known question never ask a service', () async {
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('hi');
      await rig.engine.send('what is next');

      expect(ai.requests, isEmpty);
      expect(textsOf(await rig.chat()), isNotEmpty);
    });

    test('undo never asks a service', () async {
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);

      await rig.engine.send('remind me to call sam at 3 pm');
      await rig.saveClaudeKey();
      await rig.engine.send('undo');

      expect(ai.requests, isEmpty);
      expect(await tasks(), isEmpty);
    });
  });

  group('the parser is a silent backup', () {
    test('a failed service never loses a reminder and never says so', () async {
      final ai = FakeAi()..script.add('offline');
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(understood);

      expect(ai.requests, hasLength(1));
      expect((await tasks()).map((Task t) => t.title), ['Call sam']);
      final texts = textsOf(await rig.chat());
      expect(texts.where((String t) => t.contains('built-in')), isEmpty);
    });

    test('a failed service over a message the parser cannot read still says '
        'what it always said', () async {
      final ai = FakeAi()..script.add('offline');
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(unclear);

      final texts = textsOf(await rig.chat());
      expect(texts.where((String t) => t.contains('built-in')), hasLength(1));
      expect(await tasks(), isEmpty);
    });

    test(
      'a slow service falls back to the parser once the limit passes',
      () async {
        final ai = FakeAi(delay: const Duration(milliseconds: 300))
          ..script.add(claudeText(understandText([], answer: 'Too late.')));
        final rig = Rig(
          env,
          transport: ai.transport,
          serviceLimit: const Duration(milliseconds: 5),
        );
        await rig.saveClaudeKey();

        await rig.engine.send(understood);

        expect((await tasks()).map((Task t) => t.title), ['Call sam']);
        expect(textsOf(await rig.chat()), isNot(contains('Too late.')));
      },
    );
  });

  group('questions', () {
    test('a question with an action still writes nothing', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'Water plants',
                day: '2025-12-23',
              ),
            ], answer: 'Water plants is for tomorrow.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send("What's the weather like tomorrow?");

      expect(await tasks(), isEmpty);
      expect(
        textsOf(await rig.chat()),
        contains('Water plants is for tomorrow.'),
      );
    });
  });

  group('stopping', () {
    test('cancel while the service is asked saves nothing', () async {
      final ai = FakeAi(delay: const Duration(milliseconds: 300))
        ..script.add(claudeText(understandText([])));
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      final pending = rig.engine.send(understood);
      while (ai.requests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await rig.engine.cancel();
      await pending;

      expect(await tasks(), isEmpty);
      expect((await rig.rows()).map((ChatMessage r) => r.who), ['me']);
    });
  });

  group('a correction follows the same rule', () {
    test('words alone leave the parser plan in place', () async {
      final ai = FakeAi()
        ..script.addAll([
          claudeText(understandText([], answer: 'Sure.')),
          claudeText(understandText([], answer: 'Still sure.')),
        ]);
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(understood, heard: true);
      final user = (await rig.chat()).whereType<UserEntry>().single;
      await rig.engine.send(
        'remind me to wash scooter tomorrow at 1 pm',
        heard: true,
        replaces: user.id,
      );

      expect(ai.requests, hasLength(2));
      expect((await tasks()).map((Task t) => t.title), ['Wash scooter']);
    });

    test('a failed service no longer fails the correction', () async {
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);

      await rig.engine.send(understood, heard: true);
      final user = (await rig.chat()).whereType<UserEntry>().single;

      await rig.saveClaudeKey();
      ai.script.add('offline');
      final out = await rig.engine.send(
        'remind me to wash scooter tomorrow at 1 pm',
        heard: true,
        replaces: user.id,
      );

      expect(out, SendOutcome.answered);
      expect((await tasks()).map((Task t) => t.title), ['Wash scooter']);
    });
  });

  group('review cases', () {
    Future<Rig> rigWith(FakeAi ai) async {
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();
      return rig;
    }

    test('a question back never drops a reminder the parser read', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([aiAction(action: 'question')], answer: 'When?'),
          ),
        );
      final rig = await rigWith(ai);
      await rig.engine.send('remind me tomorrow at 5 pm that the shop closes');
      expect(await env.db.select(env.db.tasks).get(), hasLength(1));
    });

    test('a reminder without a title still waits for one', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([aiAction(action: 'question')], answer: 'For what?'),
          ),
        );
      final rig = await rigWith(ai);
      await rig.engine.send('remind me tomorrow at 7 pm');
      await rig.engine.send('water the fern');
      final task = (await env.db.select(env.db.tasks).get()).single;
      expect(task.title, 'Water the fern');
      expect(task.timeMinutes, 19 * 60);
    });

    test('the service gets the time, and its task the usual lead', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'Wash scooter',
                day: dayKey(env.ctx.now().add(const Duration(days: 1))),
                time: '13:00',
              ),
            ]),
          ),
        );
      final rig = await rigWith(ai);
      await env.settings.setInt(SettingKeys.reminderLeadMinutes, 25);
      await rig.engine.send('Reminder to wash scooter at 1 pm tomorrow');
      final task = (await env.db.select(env.db.tasks).get()).single;
      expect(task.title, 'Wash scooter');
      expect(task.timeMinutes, 13 * 60);
      expect(task.reminderLeadMinutes, 25);
      expect(ai.requests.single.body, contains('local time'));
    });

    test('every kind of failure keeps the reminder, once', () async {
      for (final Object reply in <Object>[
        'offline',
        http.Response('{}', 500),
        http.Response('{}', 401),
        claudeText('not json'),
      ]) {
        final own = Env(now: DateTime.utc(2025, 12, 22, 9));
        final ai = FakeAi()..script.addAll(List<Object>.filled(6, reply));
        final rig = Rig(own, transport: ai.transport);
        await rig.saveClaudeKey();
        await rig.engine.send('Reminder to wash scooter at 1 pm tomorrow');
        final task = (await own.db.select(own.db.tasks).get()).single;
        expect(task.timeMinutes, 13 * 60, reason: '$reply');
        expect(task.day, '2025-12-23');
        await own.close();
      }
    });

    test('the named habit is saved once, from the service', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_habit',
                habit: 'Gym',
                repeat: 'daily',
                time: '18:00',
                goal: 1,
              ),
            ]),
          ),
        );
      final rig = await rigWith(ai);
      await rig.engine.send(
        'Add new habit named Gym and it repeats daily at 6 pm',
      );
      final habit = (await env.db.select(env.db.habits).get()).single;
      expect(habit.name, 'Gym');
      expect(habit.reminderMinutes, 18 * 60);
      expect(cardsOf(await rig.chat()), hasLength(1));
    });
  });
}
