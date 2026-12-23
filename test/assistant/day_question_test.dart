import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/day_question.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../agent/remote/support.dart' show actionBody;
import 'support.dart';

const String _class =
    'I have class tomorrow at 7am to 9 30 am. Its name is Biology. '
    'Remind me every Wednesday about it 30 minutes earlier.';

void main() {
  // 2025-12-25 is a Thursday.
  const String today = '2025-12-25';

  group('checkDay', () {
    test('asks for "tomorrow" just after midnight', () {
      final DayCheck c = checkDay('gym tomorrow at 7', today: today, hour: 0);
      expect(
        c.question,
        'It is just after midnight. Do you mean today, Thursday 25 December, '
        'or Friday 26 December?',
      );
    });

    test('never asks later in the day', () {
      for (final int hour in <int>[4, 9, 23]) {
        final DayCheck c = checkDay('gym tomorrow', today: today, hour: hour);
        expect(c.question, isNull);
        expect(c.text, 'gym tomorrow');
      }
    });

    test('asks when tomorrow is not the weekday that was said', () {
      final DayCheck c = checkDay(_class, today: today, hour: 15);
      expect(c.question, contains('Tomorrow is Friday'));
      expect(c.question, contains('every Wednesday'));
    });

    test('does not ask when the weekday settles it', () {
      final DayCheck c = checkDay(
        'class tomorrow at 7 am, every Thursday',
        today: today,
        hour: 0,
      );
      expect(c.question, isNull);
      expect(c.text, 'class on Thursday 25 December at 7 am, every Thursday');
      expect(
        checkDay('class tomorrow, every Friday', today: today, hour: 15).text,
        'class tomorrow, every Friday',
      );
    });
  });

  group('answerDay', () {
    test('a weekday sets the first day and the repeat', () {
      final String? t = answerDay(_class, 'Thursday', today: today);
      expect(t, contains('class on Thursday 25 December at 7am'));
      expect(t, contains('every Thursday'));
    });

    test('the weekday already said keeps the repeat', () {
      final String? t = answerDay(_class, 'wednesday', today: today);
      expect(t, contains('on Wednesday 31 December'));
      expect(t, contains('every Wednesday'));
    });

    test('today and tomorrow work, anything else is no answer', () {
      expect(
        answerDay('gym tomorrow', 'today', today: today),
        'gym on Thursday 25 December',
      );
      expect(
        answerDay('gym tomorrow', 'tomorrow', today: today),
        'gym on Friday 26 December',
      );
      expect(answerDay('gym tomorrow', 'what?', today: today), isNull);
      expect(
        answerDay('gym tomorrow', 'monday or tuesday', today: today),
        isNull,
      );
      expect(
        answerDay(
          'gym tomorrow',
          'remind me to call sam today at 5 pm please',
          today: today,
        ),
        isNull,
      );
    });
  });

  test('the question is asked once, then the whole request is sent', () async {
    final Env env = Env(now: DateTime.utc(2025, 12, 25, 0, 31));
    addTearDown(env.close);
    final FakeAi ai = FakeAi();
    final Rig rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    ai.script.add(
      claudeText(
        understandText([
          <String, Object?>{
            ...actionBody(title: 'Biology class until 9:30 am'),
            'day': '2025-12-25',
            'time': '07:00',
            'lead_minutes': 30,
            'repeat': 'weekly',
            'repeat_days': <int>[4],
          },
        ]),
      ),
    );

    await rig.engine.send(_class);
    expect(ai.requests, isEmpty);
    expect(await env.db.select(env.db.tasks).get(), isEmpty);

    await rig.engine.send('Thursday');
    expect(ai.requests, hasLength(1));
    final Task t = (await env.db.select(env.db.tasks).get()).single;
    expect(t.day, '2025-12-25');
    expect(t.timeMinutes, 7 * 60);
    expect(t.reminderLeadMinutes, 30);
    expect(t.repeat, 'week');
    final CardEntry card = (await rig.chat()).whereType<CardEntry>().single;
    expect(
      card.detail,
      'Today, 7:00 am, every Thursday, reminder 30 min before',
    );
  });

  test('another request instead of an answer is read on its own', () async {
    final Env env = Env(now: DateTime.utc(2025, 12, 25, 0, 31));
    addTearDown(env.close);
    final Rig rig = Rig(env);
    await rig.engine.send('remind me to stretch tomorrow at 7 am');
    expect(await env.db.select(env.db.tasks).get(), isEmpty);
    await rig.engine.send('remind me to call sam at 3 pm');
    await rig.engine.send('thursday');
    expect([
      for (final Task t in await env.db.select(env.db.tasks).get()) t.title,
    ], isNot(contains('Stretch')));
  });

  test('a new day is shown with the time and repeat it keeps', () async {
    final Env env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    final Rig rig = Rig(env);
    await rig.engine.send('remind me every wednesday at 7 am to water plants');
    await rig.engine.send('move water plants to thursday');
    final CardEntry card = (await rig.chat()).whereType<CardEntry>().last;
    expect(card.label, 'Task changed');
    expect(card.detail, 'Thu 25 Dec, 7:00 am, every Thursday');
    expect(card.canEdit, isTrue);
  });
}
