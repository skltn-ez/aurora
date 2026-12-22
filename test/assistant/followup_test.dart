import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  group('privacy', () {
    test('a refused secret is in no table and no service request', () async {
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('my pin is 4821');

      expect(ai.requests, isEmpty);
      expect(await tablesHolding(env.db, '4821'), isEmpty);
      final rows = await rig.rows();
      final mine = rows.where((ChatMessage r) => r.who == 'me').single;
      expect(mine.body, 'Private text, not saved');
      expect(mine.payload, isNull);
    });

    test('a secret inside a longer message never reaches a service', () async {
      final ai = FakeAi()..script.add(claudeText(understandText([])));
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('my pin is 4821 and tell me a joke about cats');

      for (final request in ai.requests) {
        expect(request.body, isNot(contains('4821')));
      }
      expect(await tablesHolding(env.db, '4821'), isEmpty);
    });

    test('a refused secret never becomes a pending title', () async {
      final rig = Rig(env);
      await rig.engine.send('remind me tonight');

      await rig.engine.send('my pin is 4821');
      await rig.engine.send('call mum');

      final leaks = await tablesHolding(env.db, '4821');
      final detail = [
        for (final t in await tasks()) 'task:${t.title}',
        for (final r in await rig.rows()) 'row:${r.who}:${r.body}',
      ].join(' | ');
      expect(leaks, isEmpty, reason: detail);
      expect((await tasks()).map((Task t) => t.title), ['call mum']);
    });
  });

  group('follow-up titles', () {
    test('a plain follow-up takes the pending time and default lead', () async {
      await env.settings.setInt(SettingKeys.reminderLeadMinutes, 15);
      final rig = Rig(env);

      await rig.engine.send('remind me tonight');
      await rig.engine.send('call mum');

      final task = (await tasks()).single;
      expect(task.title, 'call mum');
      expect(task.timeMinutes, 1200, reason: 'tonight is 20:00');
      expect(task.reminderLeadMinutes, 15);
    });

    for (final word in ['no', 'cancel', 'never mind', 'nothing', 'hoina']) {
      test('"$word" ends it with a plain answer and writes nothing', () async {
        final rig = Rig(env);

        await rig.engine.send('remind me tonight');
        await rig.engine.send(word);

        expect(await tasks(), isEmpty);
        expect(textsOf(await rig.chat()).last, 'Okay, nothing added.');
      });
    }

    test('a follow-up with its own time uses that time', () async {
      final rig = Rig(env);

      await rig.engine.send('remind me tonight');
      await rig.engine.send('call mum at 7 am');

      final task = (await tasks()).single;
      expect(task.title, 'call mum');
      expect(task.timeMinutes, 420);
    });

    test('a command drops the pending title', () async {
      final rig = Rig(env);

      await rig.engine.send('remind me tonight');
      await rig.engine.send('spent 450 on lunch');
      await rig.engine.send('call mum');

      final timed = (await tasks()).where((Task t) => t.timeMinutes != null);
      expect(timed, isEmpty);
    });

    test('the pending title ends after ten minutes', () async {
      final rig = Rig(env);

      await rig.engine.send('remind me tonight');
      env.clock.advance(const Duration(minutes: 11));
      await rig.engine.send('call mum');

      expect((await tasks()).single.timeMinutes, isNull);
    });

    test(
      'with asking on, the follow-up asks first and writes after Add it',
      () async {
        await env.settings.setBool(SettingKeys.askBeforeAdding, true);
        final rig = Rig(env);

        await rig.engine.send('remind me tonight');
        await rig.engine.send('call mum');
        expect(await tasks(), isEmpty);

        final card = lastCard(await rig.chat());
        expect(card.state, CardState.asking);
        await rig.engine.confirm(card.id);
        expect((await tasks()).single.timeMinutes, 1200);
      },
    );

    test('clearChat drops the pending title', () async {
      final rig = Rig(env);

      await rig.engine.send('remind me tonight');
      await rig.engine.clearChat();
      await rig.engine.send('call mum');

      expect((await tasks()).single.timeMinutes, isNull);
    });
  });

  group('confirm is one write', () {
    test(
      'when the card update fails, the action is not written either',
      () async {
        await env.settings.setBool(SettingKeys.askBeforeAdding, true);
        final rig = Rig(env);
        await rig.engine.send('remind me to call sam at 3 pm');
        final card = lastCard(await rig.chat());

        await env.db.customStatement(
          "CREATE TRIGGER fail_card BEFORE UPDATE ON chat_messages "
          "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
        );
        await rig.engine.confirm(card.id);

        expect(await tasks(), isEmpty);
        expect(lastCard(await rig.chat()).state, CardState.asking);
        expect(textsOf(await rig.chat()).last, contains('could not be saved'));

        await env.db.customStatement('DROP TRIGGER fail_card');
        await rig.engine.confirm(card.id);
        expect(await tasks(), hasLength(1));
      },
    );
  });
}
