import 'package:aurora/assistant/assistant.dart';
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

  Future<List<String>> ids() async =>
      (await rig.chat()).map((ChatEntry e) => e.id).toList();

  Future<int> taskCount() async =>
      (await env.db.select(env.db.tasks).get()).length;

  test('deletes only the picked messages; what they added stays', () async {
    await rig.engine.send('Remind me to call Deepa tomorrow at 10 am');
    await rig.engine.send('Remind me to buy milk tomorrow at 11 am');
    final before = await ids();
    final card = cardsOf(await rig.chat()).first;

    final deleted = await rig.engine.deleteMessages({before.first, card.id});
    expect(deleted.count, 2);
    expect(
      await ids(),
      before.where((String id) => id != before.first && id != card.id),
    );
    expect(await taskCount(), 2);
  });

  test('Undo puts them back in place, and the card can be undone', () async {
    await rig.engine.send('Remind me to call Deepa tomorrow at 10 am');
    await rig.engine.send('Remind me to buy milk tomorrow at 11 am');
    final before = await rig.rows();
    final card = cardsOf(await rig.chat()).first;

    final deleted = await rig.engine.deleteMessages({card.id});
    await rig.engine.restoreMessages(deleted);
    expect(await rig.rows(), before);
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    expect(await taskCount(), 1);
  });

  test('null deletes everything, also what the page does not list', () async {
    for (var i = 0; i < 230; i++) {
      await env.chat.addMessage(who: 'text', body: 'Message $i');
    }
    expect(await rig.chat(), hasLength(200));
    final deleted = await rig.engine.deleteMessages(null);
    expect(deleted.count, 230);
    expect(await rig.rows(), isEmpty);
    await rig.engine.restoreMessages(deleted);
    expect(await rig.rows(), hasLength(230));
  });

  test('messages sent before Undo stay below the ones that return', () async {
    for (final String text in ['a', 'b', 'c']) {
      await env.chat.addMessage(who: 'text', body: text);
    }
    final deleted = await rig.engine.deleteMessages((await ids()).toSet());
    await env.chat.addMessage(who: 'text', body: 'd');
    await env.chat.addMessage(who: 'text', body: 'e');
    await rig.engine.restoreMessages(deleted);
    expect((await rig.rows()).map((ChatMessage r) => r.body), [
      'a',
      'b',
      'c',
      'd',
      'e',
    ]);
  });

  UserEntry firstUser(List<ChatEntry> chat) =>
      chat.whereType<UserEntry>().first;

  test('a heard message without its whole answer cannot be fixed', () async {
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    final chat = await rig.chat();
    final user = firstUser(chat);
    expect(user.canFix, isTrue);

    final deleted = await rig.engine.deleteMessages({cardsOf(chat).single.id});
    expect(firstUser(await rig.chat()).canFix, isFalse);
    // The engine refuses too, or the task would be added a second time.
    expect(
      await rig.engine.send(
        'Remind me to wash scooter tomorrow at 1 pm',
        heard: true,
        replaces: user.id,
      ),
      SendOutcome.kept,
    );
    expect(await taskCount(), 1);

    await rig.engine.restoreMessages(deleted);
    expect(firstUser(await rig.chat()).canFix, isTrue);
  });

  test('fixing never takes back the answer of a deleted message', () async {
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    await rig.engine.send('Remind me to buy milk tomorrow at 11 am');
    final users = (await rig.chat()).whereType<UserEntry>().toList();

    await rig.engine.deleteMessages({users.last.id});
    expect(
      await rig.engine.send(
        'Remind me to wash scooter tomorrow at 1 pm',
        heard: true,
        replaces: users.first.id,
      ),
      SendOutcome.kept,
    );
    expect(await taskCount(), 2);
  });

  test('deleting a whole exchange leaves the one before fixable', () async {
    await rig.engine.send(
      'Remind me to watch scooter tomorrow at 1 pm',
      heard: true,
    );
    final first = (await ids()).toSet();
    await rig.engine.send('Remind me to buy milk tomorrow at 11 am');
    await rig.engine.deleteMessages((await ids()).toSet().difference(first));
    expect(firstUser(await rig.chat()).canFix, isTrue);
  });

  test('a deleted question no longer waits for its answer', () async {
    await rig.engine.send('Remind me tomorrow at 8 pm');
    expect((await rig.chat()).last, isA<TextEntry>());
    await rig.engine.deleteMessages(null);
    await rig.engine.send('Milk');
    final tasks = await env.db.select(env.db.tasks).get();
    // A new task of its own, not the reminder that was asked about.
    expect(tasks.single.timeMinutes, isNull);
  });
}
