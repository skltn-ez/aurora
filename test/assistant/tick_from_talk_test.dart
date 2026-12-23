import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/helpers.dart' show tableCounts;
import 'support.dart';

void main() {
  late Env env;
  late Rig rig;

  setUp(() async {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    rig = Rig(env);
    await env.habits.createHabit(name: 'Stretch at 7', kind: 'check');
    await env.settings.setBool(SettingKeys.noticePatterns, false);
  });

  tearDown(() => env.close());

  Future<List<HabitEntry>> entries() =>
      env.db.select(env.db.habitEntries).get();

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  Future<Map<String, int>> counts() async {
    final all = await tableCounts(env.db);
    all.remove('chatMessages');
    return all;
  }

  test(
    'the AI answers log_habit with amount 0 and one tick is saved',
    () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'log_habit', habit: 'Stretch at 7', amount: 0),
            ], answer: 'Ticked.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('Can u tick Stretch at 7 for me');

      expect(ai.requests, hasLength(1));
      final saved = await entries();
      expect(saved, hasLength(1));
      expect(saved.single.value, 1);
      expect(await tasks(), isEmpty);
      final card = lastCard(await rig.chat());
      expect(card.kind, CardKind.habit);
      expect(card.detail, 'Logged 1');

      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect(await entries(), isEmpty);
    },
  );

  test('a failed AI still ticks the named habit from the parser', () async {
    final ai = FakeAi()..script.add('offline');
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('Can u tick Stretch at 7 for me');

    expect(ai.requests, hasLength(1));
    final saved = await entries();
    expect(saved, hasLength(1));
    expect(saved.single.value, 1);
    expect(await tasks(), isEmpty);
    expect(lastCard(await rig.chat()).kind, CardKind.habit);
    final shown = textsOf(await rig.chat());
    expect(shown.where((String t) => t.contains('built-in')), isEmpty);
  });

  test('with no AI at all the parser ticks the habit', () async {
    await rig.engine.send('tick off Stretch at 7');

    final saved = await entries();
    expect(saved, hasLength(1));
    expect(saved.single.value, 1);
    expect(await tasks(), isEmpty);
    expect(lastCard(await rig.chat()).kind, CardKind.habit);
  });

  test('a logged name that is no habit completes the one open task', () async {
    final task = await env.tasks.createTask(
      title: 'Call Sam',
      day: '2025-12-22',
    );

    await rig.engine.send('log call sam');

    final all = await tasks();
    expect(all, hasLength(1));
    expect(all.single.done, isTrue);
    expect(all.single.id, task.id);
    expect(await entries(), isEmpty);
  });

  test('an exact habit wins over a task that only matches loosely', () async {
    final task = await env.tasks.createTask(
      title: 'Water the plants',
      day: '2025-12-22',
    );
    await env.habits.createHabit(name: 'Water', kind: 'check');

    await rig.engine.send('tick Water');

    expect((await tasks()).single.done, isFalse);
    expect((await entries()).single.value, 1);
    expect(task.id, isNotEmpty);
  });

  test('when both have the exact name, the kind asked for wins', () async {
    await env.tasks.createTask(title: 'Drink tea', day: '2025-12-22');
    await env.habits.createHabit(name: 'Drink tea', kind: 'check');

    await rig.engine.send('tick Drink tea');
    expect((await tasks()).single.done, isTrue);
    expect(await entries(), isEmpty);

    await rig.engine.send('log Drink tea');
    expect((await entries()).single.value, 1);
  });

  test(
    'a stepped routine is pointed at the Habits page, never an error',
    () async {
      await env.habits.createHabit(name: 'Morning routine', kind: 'steps');
      final before = await tableCounts(env.db)
        ..remove('chatMessages');

      await rig.engine.send('tick Morning routine');

      final shown = textsOf(await rig.chat());
      expect(shown.any((String t) => t.contains('Habits page')), isTrue);
      expect(shown.any((String t) => t.contains("couldn't save")), isFalse);
      expect(await entries(), isEmpty);
      expect(await counts(), before);
    },
  );

  test('a yes-or-no habit already ticked today saves nothing more', () async {
    final habit = (await env.db.select(env.db.habits).get()).single;
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 1);
    final before = await tableCounts(env.db)
      ..remove('chatMessages');

    await rig.engine.send('tick Stretch at 7');

    final shown = textsOf(await rig.chat());
    expect(shown.any((String t) => t.contains('already ticked')), isTrue);
    expect(await counts(), before);
  });

  test('"mark it done" completes the one task the chat last named', () async {
    await rig.engine.send('call sam at 5 pm');
    await rig.engine.send('yeah mark it done');

    final all = await tasks();
    expect(all, hasLength(1));
    expect(all.single.done, isTrue);
    expect(all.single.title.toLowerCase(), 'call sam');
  });

  test(
    '"mark it done" with two names asks which one and saves nothing',
    () async {
      await env.tasks.createTask(title: 'Call Sam', day: '2025-12-22');
      await env.tasks.createTask(title: 'Pay rent', day: '2025-12-22');
      await env.chat.addMessage(who: 'me', body: 'call sam and pay rent');
      final before = await tableCounts(env.db);

      await rig.engine.send('mark it done');

      final shown = textsOf(await rig.chat());
      expect(shown, contains('Which one should I mark as done?'));
      expect((await tasks()).every((Task t) => !t.done), isTrue);
      final after = await tableCounts(env.db);
      expect(after['tasks'], before['tasks']);
      expect(after['changeLogs'], before['changeLogs']);
    },
  );

  test('"mark it done" with nothing named never adds a task', () async {
    await rig.engine.send('mark it done');

    expect(await tasks(), isEmpty);
    expect(
      textsOf(await rig.chat()),
      contains('Which one should I mark as done?'),
    );
  });

  test('noise is never saved as a task', () async {
    for (final String text in <String>['Hugh?', 'huh', 'what?']) {
      await rig.engine.send(text);
    }

    expect(await tasks(), isEmpty);
    expect(await entries(), isEmpty);
  });
}
