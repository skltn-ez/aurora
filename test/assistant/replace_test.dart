import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  test('"watch scooter" replaced by a reminder leaves one task, one user message and one card; undo of the new card works', () async {
    final rig = Rig(env);
    await rig.engine.send(
      'Remind me to watch scooter at 1 pm tomorrow',
      heard: true,
    );
    final before = await rig.chat();
    final user = before.whereType<UserEntry>().single;
    expect(user.heard, isTrue);
    expect(user.canFix, isTrue);

    final out = await rig.engine.send(
      'Remind me to wash scooter at 1 pm tomorrow',
      heard: true,
      replaces: user.id,
    );
    expect(out, SendOutcome.answered);

    final rows = await rig.rows();
    final mine = rows.where((r) => r.who == 'me').toList();
    expect(mine, hasLength(1));
    expect(mine.single.body, 'Remind me to wash scooter at 1 pm tomorrow');

    final tasks = await env.db.select(env.db.tasks).get();
    expect(tasks, hasLength(1));
    expect(tasks.single.title.toLowerCase(), contains('wash scooter'));

    final chat = await rig.chat();
    expect(chat.whereType<UserEntry>(), hasLength(1));
    final cards = cardsOf(chat);
    expect(cards, hasLength(1));
    expect(cards.single.state, CardState.added);

    final undo = await rig.engine.undo(cards.single.id);
    expect(undo, UndoAnswer.done);
    final tasksAfter = await env.db.select(env.db.tasks).get();
    expect(tasksAfter, isEmpty);
  });

  test('same words after trimming changes nothing and returns kept', () async {
    final rig = Rig(env);
    await rig.engine.send('watch scooter', heard: true);
    final beforeRows = await rig.rows();
    final user = (await rig.chat()).whereType<UserEntry>().single;

    final out = await rig.engine.send(
      '  watch scooter  ',
      heard: true,
      replaces: user.id,
    );
    expect(out, SendOutcome.kept);
    expect(
      (await rig.rows()).map((r) => r.id).toList(),
      beforeRows.map((r) => r.id).toList(),
    );
  });

  test(
    'cancelled while the service answers returns stopped and keeps old turn',
    () async {
      final ai = FakeAi(delay: const Duration(milliseconds: 300))
        ..script.add(claudeText(understandText([], answer: 'Ok')));
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(
        'Remind me to watch scooter at 1 pm tomorrow',
        heard: true,
      );
      final user = (await rig.chat()).whereType<UserEntry>().single;
      final beforeIds = (await rig.rows()).map((r) => r.id).toList();

      final pending = rig.engine.send(
        'why is the sky blue',
        heard: true,
        replaces: user.id,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await rig.engine.cancel();
      expect(await pending, SendOutcome.stopped);
      expect((await rig.rows()).map((r) => r.id).toList(), beforeIds);
    },
  );

  test('service fails keeps old turn and returns kept', () async {
    final ai = FakeAi()..script.add('offline');
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send(
      'Remind me to watch scooter at 1 pm tomorrow',
      heard: true,
    );
    final user = (await rig.chat()).whereType<UserEntry>().single;
    final beforeIds = (await rig.rows()).map((r) => r.id).toList();

    final out = await rig.engine.send(
      'why is the sky blue',
      heard: true,
      replaces: user.id,
    );
    expect(out, SendOutcome.kept);
    expect((await rig.rows()).map((r) => r.id).toList(), beforeIds);
  });

  test('old task edited since keeps everything and returns kept', () async {
    final rig = Rig(env);
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    final user = (await rig.chat()).whereType<UserEntry>().single;
    final card = lastCard(await rig.chat());
    expect(card.state, CardState.added);

    final tasks = await env.db.select(env.db.tasks).get();
    await env.tasks.updateTask(
      tasks.single.copyWith(title: 'Edited title'),
      who: 'user',
    );

    final beforeIds = (await rig.rows()).map((r) => r.id).toList();
    final out = await rig.engine.send(
      'Remind me to wash scooter tomorrow at 1 pm',
      heard: true,
      replaces: user.id,
    );
    expect(out, SendOutcome.kept);
    expect((await rig.rows()).map((r) => r.id).toList(), beforeIds);
    final tasksAfter = await env.db.select(env.db.tasks).get();
    expect(tasksAfter.single.title, 'Edited title');
  });

  test('an asking card is deleted when the turn is replaced', () async {
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    final rig = Rig(env);
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    final user = (await rig.chat()).whereType<UserEntry>().single;
    final card = lastCard(await rig.chat());
    expect(card.state, CardState.asking);
    expect(user.canFix, isTrue);

    final out = await rig.engine.send(
      'Remind me to wash scooter tomorrow at 1 pm',
      heard: true,
      replaces: user.id,
    );
    expect(out, SendOutcome.answered);
    final tasks = await env.db.select(env.db.tasks).get();
    expect(tasks, isEmpty);
    final cards = cardsOf(await rig.chat());
    expect(cards, hasLength(1));
    expect(cards.single.state, CardState.asking);
    expect(cards.single.title, 'Wash scooter');
  });

  test('a later message stays when an earlier turn is replaced', () async {
    final rig = Rig(env);
    await rig.engine.send('watch scooter', heard: true);
    final firstUser = (await rig.chat()).whereType<UserEntry>().first;

    await rig.engine.send('Remind me to buy milk tomorrow', heard: false);

    final out = await rig.engine.send(
      'Remind me to wash scooter tomorrow at 1 pm',
      heard: true,
      replaces: firstUser.id,
    );
    expect(out, SendOutcome.answered);

    final rowsAfter = await rig.rows();
    expect(rowsAfter.any((r) => r.body == 'watch scooter'), isFalse);
    expect(
      rowsAfter.any((r) => r.body == 'Remind me to buy milk tomorrow'),
      isTrue,
    );
    expect(
      rowsAfter.any(
        (r) =>
            r.who == 'me' &&
            (r.body ?? '').toLowerCase().contains('wash scooter'),
      ),
      isTrue,
    );
  });

  test('heard survives restart and canFix is false for an added turn after restart', () async {
    final rig = Rig(env);
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    final before = await rig.chat();
    final user = before.whereType<UserEntry>().single;
    expect(user.heard, isTrue);
    expect(user.canFix, isTrue);

    rig.restart();
    final after = await rig.chat();
    final user2 = after.whereType<UserEntry>().single;
    expect(user2.heard, isTrue);
    expect(user2.canFix, isFalse);
  });

  test('correcting the answer to a title question keeps its time', () async {
    final rig = Rig(env);
    await rig.engine.send('remind me tomorrow at 1 pm');
    await rig.engine.send('watch scooter', heard: true);
    final before = (await env.db.select(env.db.tasks).get()).single;
    final user = (await rig.chat()).whereType<UserEntry>().last;

    final out = await rig.engine.send('wash scooter', replaces: user.id);
    expect(out, SendOutcome.answered);
    final after = (await env.db.select(env.db.tasks).get()).single;
    expect(after.title, 'Wash scooter');
    expect((after.day, after.timeMinutes), (before.day, before.timeMinutes));
    expect(after.timeMinutes, 780);
  });
}
