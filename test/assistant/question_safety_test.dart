import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// A question the built-in parser does not know, so the service is asked.
const String aQuestion = "What's the weather like tomorrow?";

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  Future<List<ChangeLog>> changes() => env.db.select(env.db.changeLogs).get();

  /// The change cards [rig] shows, which a safe turn never adds.
  Future<List<CardEntry>> changeCards(Rig rig) async =>
      cardsOf(await rig.chat())
          .where((CardEntry c) => c.kind == CardKind.change)
          .toList();

  group('a question never writes', () {
    test(
      'the same day and time on a one-off task leave nothing behind',
      () async {
        final task = await env.tasks.createTask(
          title: 'Call the bank',
          day: '2025-12-22',
          timeMinutes: 600,
          reminderLeadMinutes: 10,
        );
        final beforeChanges = (await changes()).length;

        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'call the bank',
                  day: '2025-12-22',
                  time: '10:00',
                ),
              ], answer: 'Call the bank is at 10:00 today.'),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send(aQuestion);

        expect(ai.requests, hasLength(1));
        final after = await tasks();
        expect(after, hasLength(1));
        expect(after.single, task);
        expect(after.single.updatedAtUtc, task.updatedAtUtc);
        expect(await changes(), hasLength(beforeChanges));
        expect(await changeCards(rig), isEmpty);
        expect(
          textsOf(await rig.chat()),
          contains('Call the bank is at 10:00 am today.'),
        );
      },
    );

    test('a change to another day is dropped too', () async {
      final task = await env.tasks.createTask(
        title: 'Dentist',
        day: '2025-12-25',
        timeMinutes: 900,
      );
      final beforeChanges = (await changes()).length;

      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'change_task',
                task: 'dentist',
                day: '2025-12-27',
                time: '16:30',
              ),
            ], answer: 'Dentist is on Thursday at 3:00 pm.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(aQuestion);

      final after = await tasks();
      expect(after, hasLength(1));
      expect(after.single, task);
      expect(after.single.updatedAtUtc, task.updatedAtUtc);
      expect(await changes(), hasLength(beforeChanges));
      expect(await changeCards(rig), isEmpty);
    });

    test('a delete asked for by a question deletes nothing', () async {
      final task = await env.tasks.createTask(
        title: 'Pay the bill',
        day: '2025-12-22',
      );
      final beforeChanges = (await changes()).length;

      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'delete_task', task: 'pay the bill'),
            ], answer: 'Pay the bill is due today.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(aQuestion);

      expect(await tasks(), hasLength(1));
      expect((await tasks()).single, task);
      expect(await changes(), hasLength(beforeChanges));
      expect(await changeCards(rig), isEmpty);
    });

    test('an undo asked for by a question undoes nothing', () async {
      await env.tasks.createTask(title: 'Call the bank', day: '2025-12-22');
      final beforeChanges = await changes();
      expect(beforeChanges, hasLength(1));

      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(action: 'undo_last'),
            ], answer: 'Nothing was undone.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(aQuestion);

      expect(await tasks(), hasLength(1));
      final after = await changes();
      expect(after, hasLength(1));
      expect(after.single.undone, isFalse);
      expect(after.single.undoOf, isNull);
      expect(await changeCards(rig), isEmpty);
    });

    test('a corrected question changes nothing either', () async {
      final task = await env.tasks.createTask(
        title: 'Call the bank',
        day: '2025-12-22',
        timeMinutes: 600,
      );
      final ai = FakeAi();
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send("What's the weather like?", heard: true);
      final user = (await rig.chat()).whereType<UserEntry>().single;
      final beforeChanges = (await changes()).length;

      ai.script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'change_task',
              task: 'call the bank',
              day: '2025-12-22',
              time: '10:00',
            ),
          ], answer: 'Call the bank is at 10:00.'),
        ),
      );
      await rig.engine.send(aQuestion, heard: true, replaces: user.id);

      final after = await tasks();
      expect(after, hasLength(1));
      expect(after.single, task);
      expect(after.single.updatedAtUtc, task.updatedAtUtc);
      expect(await changes(), hasLength(beforeChanges));
      expect(await changeCards(rig), isEmpty);
    });

    test('a real move in a request still works', () async {
      await env.tasks.createTask(
        title: 'Piano lesson',
        day: '2025-12-22',
        timeMinutes: 600,
      );

      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'change_task',
                task: 'piano lesson',
                time: '18:00',
              ),
            ], answer: 'Moved the piano lesson to 18:00.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('postpone my piano lesson by an hour');

      final after = await tasks();
      expect(after, hasLength(1));
      expect(after.single.timeMinutes, 1080);
      expect(after.single.day, '2025-12-22');
      expect(await changeCards(rig), hasLength(1));
    });

    test(
      'a request that changes nothing says so when the service is silent',
      () async {
        await env.tasks.createTask(
          title: 'Piano lesson',
          day: '2025-12-22',
          timeMinutes: 600,
        );

        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'piano lesson',
                  day: '2025-12-22',
                  time: '10:00',
                ),
              ], answer: ''),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send('postpone my piano lesson by an hour');

        expect(
          textsOf(await rig.chat()),
          contains('"Piano lesson" is already set like that.'),
        );
        expect(await changeCards(rig), isEmpty);
      },
    );

    test(
      'a repeating task keeps its start day, and a real move still lands',
      () async {
        final task = await env.tasks.createTask(
          title: 'Gym',
          day: '2025-12-20',
          timeMinutes: 1020,
          repeat: 'day',
        );

        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'gym',
                  day: '2025-12-22',
                  time: '17:00',
                ),
              ], answer: 'Gym is at 17:00 today.'),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send(aQuestion);

        final after = await tasks();
        expect(after, hasLength(1));
        expect(after.single.day, '2025-12-20');
        expect(after.single.repeat, 'day');
        expect(after.single.id, task.id);
        expect(await changeCards(rig), isEmpty);
      },
    );

    test(
      'an answer about tomorrow keeps the task and reads the date out',
      () async {
        final task = await env.tasks.createTask(
          title: 'Call the bank',
          day: '2025-12-23',
          timeMinutes: 660,
        );
        final beforeChanges = (await changes()).length;
        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'call the bank',
                  day: '2025-12-23',
                  time: '11:00',
                ),
              ], answer: 'Tomorrow (2025-12-23), you have Call the bank.'),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send('When do I call the bank tomorrow');

        expect((await tasks()).single, task);
        expect(await changes(), hasLength(beforeChanges));
        expect(await changeCards(rig), isEmpty);
        expect(
          textsOf(await rig.chat()),
          contains('Tomorrow (Tuesday, 23 December), you have Call the bank.'),
        );
      },
    );

    test(
      'a request that names the day of a repeat keeps its start day',
      () async {
        await env.tasks.createTask(
          title: 'Piano lesson',
          day: '2025-12-20',
          timeMinutes: 1020,
          repeat: 'day',
        );
        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'piano lesson',
                  day: '2025-12-22',
                  time: '19:00',
                ),
              ], answer: 'Moved to 7 pm.'),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send('postpone my piano lesson by an hour');

        final after = (await tasks()).single;
        expect(after.day, '2025-12-20');
        expect(after.timeMinutes, 1140);
        expect(await changeCards(rig), hasLength(1));
      },
    );
  });

  group('readableDates', () {
    const today = '2025-12-22';

    test('a date this year loses its year', () {
      expect(
        readableDates('Tomorrow is 2025-12-23.', today),
        'Tomorrow is Tuesday, 23 December.',
      );
    });

    test('a date in another year keeps its year', () {
      expect(
        readableDates('Due 2026-12-24.', today),
        'Due Thursday, 24 December 2026.',
      );
    });

    test('a date that does not exist is left alone', () {
      expect(readableDates('Bad 2026-13-40.', today), 'Bad 2026-13-40.');
      expect(readableDates('Bad 2025-02-30.', today), 'Bad 2025-02-30.');
    });

    test('digits joined to other digits or letters are left alone', () {
      expect(readableDates('ref12025-12-23', today), 'ref12025-12-23');
      expect(readableDates('2025-12-231', today), '2025-12-231');
      expect(readableDates('id-2025-12-23', today), 'id-2025-12-23');
    });

    test('two dates in one answer are both read out', () {
      expect(
        readableDates('From 2025-12-23 to 2025-12-25', today),
        'From Tuesday, 23 December to Thursday, 25 December',
      );
    });

    test('text without a date is unchanged', () {
      expect(readableDates('Nothing on then.', today), 'Nothing on then.');
    });
  });

  group('readableClock', () {
    test('24-hour times are written the way the app says them', () {
      expect(readableClock('Dentist at 13:00.'), 'Dentist at 1:00 pm.');
      expect(readableClock('Take it at 09:30.'), 'Take it at 9:30 am.');
      expect(
        readableClock('Between 13:00 and 18:45.'),
        'Between 1:00 pm and 6:45 pm.',
      );
    });

    test('a time that already says am or pm is left alone', () {
      expect(readableClock('At 13:00 pm.'), 'At 13:00 pm.');
      expect(readableClock('At 09:30 a.m.'), 'At 09:30 a.m.');
      expect(readableClock('At 1:00 pm.'), 'At 1:00 pm.');
    });

    test('scores, ratios and seconds are left alone', () {
      expect(readableClock('Score 16:9.'), 'Score 16:9.');
      expect(readableClock('Ratio 16:9 and 4:3.'), 'Ratio 16:9 and 4:3.');
      expect(readableClock('Duration 01:20:30.'), 'Duration 01:20:30.');
      expect(readableClock('At 13:00:15.'), 'At 13:00:15.');
    });

    test('digits inside a longer number are left alone', () {
      expect(readableClock('Code v113:00 here.'), 'Code v113:00 here.');
      expect(readableClock('ref 113:00'), 'ref 113:00');
    });

    test('text without a time is unchanged', () {
      expect(readableClock('Nothing on then.'), 'Nothing on then.');
    });
  });
}
