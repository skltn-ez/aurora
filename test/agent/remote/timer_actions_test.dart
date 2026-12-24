import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  AiUnderstanding parse(Map<String, Object?> action) => parseUnderstanding(
    understandJson([action]),
    today: kToday,
    currency: 'Rs',
  );

  void expectBad(Map<String, Object?> action) {
    expect(
      () => parse(action),
      throwsA(
        isA<AiError>().having(
          (AiError e) => e.kind,
          'kind',
          AiErrorKind.badResponse,
        ),
      ),
    );
  }

  test('start_timer reads seconds and the name', () {
    final u = parse(
      actionBody(action: 'start_timer', timerSeconds: 90, timerName: 'Tea'),
    );
    expect(u.result, isA<StartTimer>());
    final start = u.result! as StartTimer;
    expect(start.length, const Duration(seconds: 90));
    expect(start.name, 'Tea');
  });

  test('start_timer refuses no length and more than a day', () {
    expectBad(actionBody(action: 'start_timer', timerSeconds: 0));
    expectBad(actionBody(action: 'start_timer', timerSeconds: 86401));
  });

  test('change_timer reads cancel, pause, resume and add_time', () {
    final pause =
        parse(
              actionBody(
                action: 'change_timer',
                timerChange: 'pause',
                timerName: 'Rice',
              ),
            ).result!
            as ChangeTimer;
    expect(pause.kind, TimerChangeKind.pause);
    expect(pause.name, 'Rice');

    final add =
        parse(
              actionBody(
                action: 'change_timer',
                timerChange: 'add_time',
                timerSeconds: 300,
              ),
            ).result!
            as ChangeTimer;
    expect(add.kind, TimerChangeKind.addTime);
    expect(add.name, isNull);
    expect(add.amount, const Duration(minutes: 5));
  });

  test('change_timer refuses an unknown change and no time to add', () {
    expectBad(actionBody(action: 'change_timer', timerChange: 'restart'));
    expectBad(actionBody(action: 'change_timer', timerChange: 'add_time'));
  });

  test('timer_question reads the name and checks it', () {
    final q =
        parse(actionBody(action: 'timer_question', timerName: 'Microwave'))
                .result!
            as TimerQuestion;
    expect(q.name, 'Microwave');
    final any = parse(actionBody(action: 'timer_question')).result;
    expect((any! as TimerQuestion).name, isNull);
    expectBad(actionBody(action: 'timer_question', timerName: 'x' * 61));
  });

  test('the schema and instructions include the timer actions', () {
    final schema = understandSchema();
    final items = (schema['properties']! as Map)['actions']! as Map;
    final props = (items['items']! as Map)['properties']! as Map;
    expect((props['action']! as Map)['enum'], contains('start_timer'));
    expect((props['action']! as Map)['enum'], contains('change_timer'));
    expect((props['action']! as Map)['enum'], contains('timer_question'));
    expect(props.keys, contains('timer_seconds'));
    expect(props.keys, contains('timer_name'));
    expect(props.keys, contains('timer_change'));
    final prompt = understandPrompt(
      AiRequest(text: 'hi', today: kToday, timeZone: 'UTC'),
    );
    expect(prompt, contains('start_timer'));
    expect(prompt, contains('timer_question'));
  });

  test('the prompt tells the AI about at most five running timers', () {
    final request = AiRequest(
      text: 'pause the timer',
      today: kToday,
      timeZone: 'UTC',
      data: AiAppData(
        timerLines: [
          for (var i = 1; i <= 6; i++)
            'Timer $i: $i min left, ends at 9:0$i am.',
        ],
      ),
    );
    final prompt = understandPrompt(request);
    expect(prompt, contains('running timers:'));
    expect(prompt, contains('Timer 1:'));
    expect(prompt, contains('Timer 5:'));
    expect(prompt, isNot(contains('Timer 6:')));
  });
}
