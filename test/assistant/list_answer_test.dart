import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

TextEntry _listEntry(List<ChatEntry> chat) =>
    chat.whereType<TextEntry>().firstWhere((TextEntry t) => t.list != null);

void main() {
  late Env env;
  final List<Rig> rigs = <Rig>[];

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 23, 14));
  });

  tearDown(() async {
    for (final Rig rig in rigs) {
      await rig.engine.dispose();
    }
    rigs.clear();
    await env.close();
  });

  Rig rig({FakeAi? ai}) {
    final Rig r = Rig(env, transport: ai?.transport);
    rigs.add(r);
    return r;
  }

  test('built-in task list has open tasks by time, no time last, done '
      'after them', () async {
    await env.tasks.createTask(
      title: 'Lunch',
      day: '2026-12-23',
      timeMinutes: 14 * 60,
    );
    await env.tasks.createTask(title: 'Pay rent', day: '2026-12-23');
    final Task stretch = await env.tasks.createTask(
      title: 'Stretch',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );
    await env.tasks.setDone(stretch.id, '2026-12-23', true);
    await env.tasks.createTask(
      title: 'Call',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );

    final Rig r = rig();
    await r.engine.send('list the tasks for today');

    final TextEntry entry = _listEntry(await r.chat());
    final TalkList list = entry.list!;
    expect(list.kind, TalkListKind.tasks);
    expect(list.heading, 'Today, 3 tasks');
    expect(list.rows.map((TalkListRow x) => x.title), <String>[
      'Call',
      'Lunch',
      'Pay rent',
      'Stretch',
    ]);
    expect(list.rows.map((TalkListRow x) => x.right), <String?>[
      '9:00 am',
      '2:00 pm',
      'No time',
      '9:00 am',
    ]);
    expect(list.rows.last.done, isTrue);
    expect(entry.text, startsWith('Today you have 4 tasks'));
  });

  test('day list counts open tasks and merged events', () async {
    await env.tasks.createTask(
      title: 'Call',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );
    for (final String source in <String>['a', 'b']) {
      await env.calendar.upsertEvent(
        title: 'Standup',
        day: '2026-12-23',
        startMinutes: 10 * 60,
        endMinutes: 11 * 60,
        source: source,
        externalId: 'standup',
      );
    }
    final Rig r = rig();
    await r.engine.send('what do I have today');
    final TalkList list = _listEntry(await r.chat()).list!;
    expect(list.kind, TalkListKind.day);
    expect(list.heading, 'Today, 1 task and 1 event');
    expect(list.rows.map((TalkListRow x) => x.title), <String>[
      'Call',
      'Standup',
    ]);
    expect(list.rows.last.right, '10:00 am');
  });

  test('the day in words names only what is still open', () async {
    final Task call = await env.tasks.createTask(
      title: 'Call',
      day: '2026-12-23',
    );
    await env.tasks.createTask(title: 'Gym', day: '2026-12-23');
    await env.tasks.setDone(call.id, '2026-12-23', true);
    final Rig r = rig();
    await r.engine.send('what do I have today');
    expect(_listEntry(await r.chat()).text, 'Today you have 1 task: Gym.');
  });

  test('the spending total covers more expenses than the rows', () async {
    for (var i = 0; i < 35; i++) {
      await env.money.addTransaction(
        kind: 'expense',
        amountMinor: 10000,
        day: '2026-12-23',
        note: 'Snack $i',
      );
    }
    final Rig r = rig();
    await r.engine.send('what did I spend today');
    final TalkList list = _listEntry(await r.chat()).list!;
    expect(list.rows, hasLength(maxTalkListRows));
    expect(list.heading, contains('3,500'));
  });

  test('nothing planned is a short sentence, not a list', () async {
    final Rig r = rig();
    await r.engine.send('what do I have tomorrow');
    final List<ChatEntry> chat = await r.chat();
    expect(
      chat.whereType<TextEntry>().where((TextEntry t) => t.list != null),
      isEmpty,
    );
    expect(
      textsOf(chat).last,
      'Nothing is planned for tomorrow, Thursday 24 December.',
    );
  });

  test('before 4 am, tomorrow answers both days', () async {
    env.clock.now = DateTime.utc(2026, 12, 23, 0, 50);
    await env.tasks.createTask(
      title: 'Early walk',
      day: '2026-12-23',
      timeMinutes: 6 * 60,
    );
    await env.tasks.createTask(
      title: 'Call bank',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );
    final Rig r = rig();
    await r.engine.send("what's on tomorrow");
    final List<TalkList> lists = (await r.chat())
        .whereType<TextEntry>()
        .where((TextEntry t) => t.list != null)
        .map((TextEntry t) => t.list!)
        .toList();
    expect(lists.map((TalkList l) => l.heading), <String>[
      'Today, 1 task',
      'Tomorrow, 1 task',
    ]);
  });

  test('AI show_list is used and its own sentence is left out', () async {
    await env.tasks.createTask(
      title: 'Call',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );
    final FakeAi ai = FakeAi()
      ..script.add(
        claudeText(
          understandText(<Map<String, Object?>>[
            aiAction(action: 'show_list', listKind: 'tasks', day: '2026-12-23'),
          ], answer: 'Here are your tasks for today.'),
        ),
      );
    final Rig r = rig(ai: ai);
    await r.saveClaudeKey();
    await r.engine.send('give me a rundown of the things on my plate today');

    final List<ChatEntry> chat = await r.chat();
    final TextEntry entry = _listEntry(chat);
    expect(entry.list!.rows.single.title, 'Call');
    expect(entry.text, isNot(contains('Here are your tasks')));
    expect(textsOf(chat), isNot(contains('Here are your tasks for today.')));
  });

  test(
    'an advice question still shows the AI sentence beside the list',
    () async {
      final FakeAi ai = FakeAi()
        ..script.add(
          claudeText(
            understandText(<Map<String, Object?>>[
              aiAction(
                action: 'show_list',
                listKind: 'meals',
                day: '2026-12-23',
              ),
            ], answer: 'Try some dal tonight.'),
          ),
        );
      final Rig r = rig(ai: ai);
      await r.saveClaudeKey();
      await r.engine.send('what should I eat today');

      final List<ChatEntry> chat = await r.chat();
      expect(textsOf(chat), contains('Try some dal tonight.'));
    },
  );
}
