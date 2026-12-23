import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const String hourlySentence =
    'Start a new habit to remind me to drink water every one hour daily';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<Habit>> habits() => env.db.select(env.db.habits).get();

  group('a repeating habit is saved as it was said', () {
    test('the service gap 60 is saved with the default day hours', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_habit',
                habit: 'Drink water',
                repeat: 'daily',
                goal: 1,
                everyMinutes: 60,
              ),
            ], answer: 'Added: drink water every hour.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(hourlySentence);

      expect(ai.requests, hasLength(1));
      final habit = (await habits()).single;
      expect(habit.name, 'Drink water');
      expect(habit.kind, 'check');
      expect(habit.reminderMinutes, 480);
      expect(habit.reminderEveryMinutes, 60);
      expect(habit.reminderUntilMinutes, 1320);
      final card = lastCard(await rig.chat());
      expect(card.detail, contains('every hour, 8:00 am to 10:00 pm'));
    });

    test(
      'a service reply with no gap saves none and its claim is hidden',
      () async {
        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'add_habit',
                  habit: 'Drink water',
                  repeat: 'daily',
                  goal: 1,
                  everyMinutes: 0,
                  untilMinutes: 0,
                ),
              ], answer: 'Added: drink water every hour, 8:00 am to 10:00 pm.'),
            ),
          );
        final rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();

        await rig.engine.send(hourlySentence);

        final habit = (await habits()).single;
        expect(habit.name, 'Drink water');
        expect(habit.reminderMinutes, isNull);
        expect(habit.reminderEveryMinutes, isNull);
        expect(habit.reminderUntilMinutes, isNull);
        final entries = await rig.chat();
        final shown = textsOf(entries).join(' ');
        expect(shown, isNot(contains('every hour')));
        expect(shown, isNot(contains('8:00 am to 10:00 pm')));
        final card = lastCard(entries);
        expect(card.detail, isNot(contains('every')));
        expect(card.detail, isNot(contains('8:00 am')));
      },
    );

    test('without a key the built-in parser saves the hourly habit', () async {
      final rig = Rig(env);

      await rig.engine.send(hourlySentence);

      final habit = (await habits()).single;
      expect(habit.name, 'Drink water');
      expect(habit.kind, 'check');
      expect(habit.weekdays, '0,1,2,3,4,5,6');
      expect(habit.reminderMinutes, 480);
      expect(habit.reminderEveryMinutes, 60);
      expect(habit.reminderUntilMinutes, 1320);
      final card = lastCard(await rig.chat());
      expect(card.detail, contains('every hour, 8:00 am to 10:00 pm'));
    });

    test('an interval under 15 minutes is saved as 15 and shown', () async {
      final rig = Rig(env);

      await rig.engine.send('remind me to drink water every 10 minutes');

      final habit = (await habits()).single;
      expect(habit.name, 'Drink water');
      expect(habit.reminderMinutes, 480);
      expect(habit.reminderEveryMinutes, 15);
      expect(habit.reminderUntilMinutes, 1320);
      final card = lastCard(await rig.chat());
      expect(card.detail, contains('every 15 min, 8:00 am to 10:00 pm'));
    });
  });

  test('a saved task hides service words that claim 13:00', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'add_task',
              title: 'Wash scooter',
              day: '2025-12-23',
              time: '13:00',
            ),
          ], answer: 'Reminder set for 13:00 tomorrow.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('Reminder to wash scooter at 1 pm tomorrow');

    final task = (await env.db.select(env.db.tasks).get()).single;
    expect(task.title, 'Wash scooter');
    expect(task.timeMinutes, 780);
    final entries = await rig.chat();
    expect(
      textsOf(entries),
      isNot(contains('Reminder set for 13:00 tomorrow.')),
    );
    expect(textsOf(entries).join(' '), isNot(contains('13:00')));
  });

  test('an old habit card without the repeat fields still loads', () {
    final CardPayload? payload = CardPayload.fromJson(<String, Object?>{
      'v': payloadVersion,
      'kind': 'habit',
      'state': 'added',
      'label': 'Habit added',
      'title': 'Gym',
      'detail': 'Check off each day, 6:00 pm',
      'target': null,
      'action': <String, Object?>{
        't': 'addHabit',
        'name': 'Gym',
        'kind': 'check',
        'weekdays': <int>[0, 1, 2, 3, 4, 5, 6],
        'goal': null,
        'unit': '',
        'reminder': 1080,
      },
    });
    expect(payload, isNotNull);
    final AddHabitAction action = payload!.action as AddHabitAction;
    expect(action.name, 'Gym');
    expect(action.reminderMinutes, 1080);
    expect(action.everyMinutes, isNull);
    expect(action.untilMinutes, isNull);
  });

  test('a question with a habit action still writes nothing', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'add_habit',
              habit: 'Drink water',
              repeat: 'daily',
              goal: 1,
              everyMinutes: 60,
            ),
          ], answer: 'Drink water is every hour.'),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send("What's the weather like tomorrow?");

    expect(await habits(), isEmpty);
    expect(textsOf(await rig.chat()), contains('Drink water is every hour.'));
  });

  test(
    'words beside a saved change show when the service also asked',
    () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'Call Sam',
                day: '2025-12-23',
                time: '15:00',
              ),
              aiAction(action: 'question'),
            ], answer: 'Added Call Sam at 3:00 pm. Anything else?'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('remind me to call sam at 3 pm tomorrow');

      expect(
        (await env.db.select(env.db.tasks).get()).single.title,
        'Call Sam',
      );
      expect(
        textsOf(await rig.chat()),
        contains('Added Call Sam at 3:00 pm. Anything else?'),
      );
    },
  );
}
