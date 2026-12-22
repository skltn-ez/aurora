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

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  test(
    'a task sentence writes one card and one task, and Undo takes it back',
    () async {
      await rig.engine.send('remind me to call mum at 6');

      final card = lastCard(await rig.chat());
      expect(card.kind, CardKind.task);
      expect(card.state, CardState.added);
      expect(card.canUndo, isTrue);
      expect(card.canEdit, isTrue);
      expect(card.label, 'Reminder set');
      expect((await tasks()).map((Task t) => t.title), ['call mum']);

      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect(await tasks(), isEmpty);
      expect(lastCard(await rig.chat()).state, CardState.undone);
    },
  );

  test(
    'with asking on, nothing is written before Add it, and two Adds write once',
    () async {
      await env.settings.setBool(SettingKeys.askBeforeAdding, true);
      await rig.engine.send('remind me to call mum at 6');
      expect(await tasks(), isEmpty);

      final asking = lastCard(await rig.chat());
      expect(asking.state, CardState.asking);
      expect(asking.label, 'Should I add this?');
      expect(asking.canUndo, isFalse);

      await Future.wait([
        rig.engine.confirm(asking.id),
        rig.engine.confirm(asking.id),
      ]);
      expect(await tasks(), hasLength(1));
      final added = lastCard(await rig.chat());
      expect(added.state, CardState.added);
      expect(added.canUndo, isTrue);
    },
  );

  test('Don\'t add leaves nothing behind', () async {
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    await rig.engine.send('remind me to call mum at 6');
    final asking = lastCard(await rig.chat());

    await rig.engine.reject(asking.id);
    expect(await tasks(), isEmpty);
    expect(lastCard(await rig.chat()).state, CardState.declined);
  });

  test('an asking card still works after a restart', () async {
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    await rig.engine.send('remind me to call mum at 6');
    final asking = lastCard(await rig.chat());

    rig.restart();
    await rig.engine.confirm(asking.id);
    expect(await tasks(), hasLength(1));
  });

  test('after a restart an added card cannot be undone', () async {
    await rig.engine.send('remind me to call mum at 6');
    final added = lastCard(await rig.chat());
    expect(added.canUndo, isTrue);

    rig.restart();
    final after = lastCard(await rig.chat());
    expect(after.state, CardState.added);
    expect(after.canUndo, isFalse);
    expect(await rig.engine.undo(after.id), UndoAnswer.gone);
    expect(await tasks(), hasLength(1));
  });

  test('Undo after a later change leaves that change alone', () async {
    await rig.engine.send('remind me to call mum at 6');
    final card = lastCard(await rig.chat());
    final task = (await tasks()).single;

    await env.tasks.setDone(task.id, task.day, true);

    expect(await rig.engine.undo(card.id), UndoAnswer.changedSince);
    expect((await tasks()).single.done, isTrue);
  });

  test('a second Undo of the same card says it is gone', () async {
    await rig.engine.send('remind me to call mum at 6');
    final card = lastCard(await rig.chat());
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    expect(await rig.engine.undo(card.id), UndoAnswer.gone);
  });

  test('two sends at once are answered in order, each with its card', () async {
    await Future.wait([
      rig.engine.send('remind me to call mum at 6'),
      rig.engine.send('remind me to call sam at 3'),
    ]);

    final rows = await rig.rows();
    expect(rows.map((ChatMessage r) => r.who).toList(), [
      'me',
      'card',
      'me',
      'card',
    ]);
    expect(await tasks(), hasLength(2));
  });

  test(
    'one message with two actions gives two cards, each undone on its own',
    () async {
      await rig.engine.send(
        'remind me to call mum at 6 and spent 450 on lunch',
      );

      final cards = cardsOf(await rig.chat());
      expect(cards.map((CardEntry c) => c.kind), [
        CardKind.task,
        CardKind.money,
      ]);
      expect(cards.every((CardEntry c) => c.canUndo), isTrue);

      expect(await rig.engine.undo(cards.first.id), UndoAnswer.done);
      final money = await env.db.select(env.db.transactions).get();
      expect(money, hasLength(1), reason: 'the spending stays');
      expect(await tasks(), isEmpty);
    },
  );

  test('cancel while the service is answering adds nothing', () async {
    final slow = FakeAi(delay: const Duration(milliseconds: 300));
    final slowRig = Rig(env, transport: slow.transport);
    await slowRig.saveClaudeKey();
    slow.script.add(
      claudeText(
        understandText([
          aiAction(
            action: 'add_task',
            title: 'Water plants',
            day: '2025-12-23',
          ),
        ]),
      ),
    );

    final pending = slowRig.engine.send('tell me a joke about cats');
    while (slow.requests.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await slowRig.engine.cancel();
    await pending;

    expect(await tasks(), isEmpty);
    final rows = await slowRig.rows();
    expect(rows.map((ChatMessage r) => r.who).toList(), ['me']);
  });
}
