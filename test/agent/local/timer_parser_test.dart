import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime.utc(2025, 12, 22, 9, 0);

  LocalAgentResult parse(String text) => LocalAgent.parse(
    text,
    now,
    const LocalAgentContext(timerNames: <String>['Microwave']),
  );

  void expectStart(String text, Duration length, String name) {
    final result = parse(text);
    expect(result, isA<StartTimer>(), reason: text);
    final start = result as StartTimer;
    expect(start.length, length, reason: text);
    expect(start.name, name, reason: text);
  }

  void expectChange(
    String text,
    TimerChangeKind kind, {
    String? name,
    Duration amount = Duration.zero,
  }) {
    final result = parse(text);
    expect(result, isA<ChangeTimer>(), reason: text);
    final change = result as ChangeTimer;
    expect(change.kind, kind, reason: text);
    expect(change.name, name, reason: text);
    expect(change.amount, amount, reason: text);
  }

  void expectQuestion(String text, String? name) {
    final result = parse(text);
    expect(result, isA<TimerQuestion>(), reason: text);
    expect((result as TimerQuestion).name, name, reason: text);
  }

  group('starts timers', () {
    test('with the length before or after the word timer', () {
      expectStart(
        '20 min timer for microwave',
        const Duration(minutes: 20),
        'Microwave',
      );
      expectStart(
        'set a timer for 20 minutes',
        const Duration(minutes: 20),
        '',
      );
      expectStart('timer 5 min', const Duration(minutes: 5), '');
      expectStart(
        'start a 1 hour 30 min timer called laundry',
        const Duration(minutes: 90),
        'Laundry',
      );
      expectStart(
        'microwave timer 20 min',
        const Duration(minutes: 20),
        'Microwave',
      );
      expectStart('1h30m timer', const Duration(minutes: 90), '');
      expectStart('90 second timer', const Duration(seconds: 90), '');
      expectStart('half an hour timer', const Duration(minutes: 30), '');
      expectStart('a minute and a half timer', const Duration(seconds: 90), '');
      expectStart('ten minute tea timer', const Duration(minutes: 10), 'Tea');
      expectStart('countdown 10 minutes', const Duration(minutes: 10), '');
      expectStart(
        'timer for 25 mins to study',
        const Duration(minutes: 25),
        'Study',
      );
    });

    test('with please, hey and can you, and without punctuation', () {
      expectStart(
        'please set a timer for 10 minutes',
        const Duration(minutes: 10),
        '',
      );
      expectStart(
        'hey 20 min timer for the oven',
        const Duration(minutes: 20),
        'Oven',
      );
      expectStart(
        'can you set a timer for 5 minutes',
        const Duration(minutes: 5),
        '',
      );
      expectStart(
        'hey can you start a 2 minute timer called tea',
        const Duration(minutes: 2),
        'Tea',
      );
      expectStart(
        'set a timer for 20 minutes.',
        const Duration(minutes: 20),
        '',
      );
    });

    test('set a timer with no length yet keeps the name', () {
      expectStart('set a timer', Duration.zero, '');
      expectStart('set a timer called laundry', Duration.zero, 'Laundry');
      expectStart('set a timer for the oven', Duration.zero, 'Oven');
      expectStart(
        'set a timer for 20 minutes',
        const Duration(minutes: 20),
        '',
      );
    });

    test('several timers in one message', () {
      final result = parse('set 2 timers: 5 min eggs and 10 min rice');
      expect(result, isA<Several>());
      final items = (result as Several).results.cast<StartTimer>();
      expect(items, hasLength(2));
      expect(items[0].length, const Duration(minutes: 5));
      expect(items[0].name, 'Eggs');
      expect(items[1].length, const Duration(minutes: 10));
      expect(items[1].name, 'Rice');
    });

    test('a timer and a reminder in one message both parse', () {
      final result = parse(
        '20 min timer for microwave and remind me to call Sam at 6 pm',
      );
      expect(result, isA<Several>());
      final items = (result as Several).results;
      expect(items.whereType<StartTimer>(), hasLength(1));
      expect(items.whereType<AddTask>(), hasLength(1));
    });
  });

  group('changes timers', () {
    test('cancel, pause, resume and add time', () {
      expectChange(
        'cancel the microwave timer',
        TimerChangeKind.cancel,
        name: 'Microwave',
      );
      expectChange('stop timer', TimerChangeKind.cancel);
      expectChange('pause the timer', TimerChangeKind.pause);
      expectChange('resume tea timer', TimerChangeKind.resume, name: 'Tea');
      expectChange(
        'add 5 minutes to the rice timer',
        TimerChangeKind.addTime,
        name: 'Rice',
        amount: const Duration(minutes: 5),
      );
    });
  });

  group('questions', () {
    test('how long is left and which timers are running', () {
      expectQuestion('how long is left on the microwave', 'Microwave');
      expectQuestion('how much time is left on my timer', null);
      expectQuestion('any timers running', null);
      expectQuestion('how long is left on the microwave timer', 'Microwave');
    });
  });

  group('not timers', () {
    test('reminders, shopping, broken timers and studying stay as before', () {
      expect(
        parse('remind me in 20 minutes to check the oven'),
        isA<AddTask>(),
      );
      expect(parse('buy a kitchen timer'), isNot(isA<StartTimer>()));
      expect(parse('timer broke, call the shop'), isNot(isA<StartTimer>()));
      expect(parse('study 20 minutes'), isNot(isA<StartTimer>()));
      expect(parse('work out for 20 min'), isNot(isA<StartTimer>()));
    });
  });

  test('every way to say a length', () {
    const lengths = <String, Duration>{
      'set timer 1h30': Duration(minutes: 90),
      'set a timer for 1h 30m': Duration(minutes: 90),
      'twenty five minute timer': Duration(minutes: 25),
      'timer for twenty-five minutes': Duration(minutes: 25),
      'timer for two and a half hours': Duration(minutes: 150),
      'timer 1.5 hours': Duration(minutes: 90),
      '90s timer': Duration(seconds: 90),
      'an hour and a half timer': Duration(minutes: 90),
      'timer 20': Duration(minutes: 20),
      'set a timer for 20': Duration(minutes: 20),
      'add a 5 min timer': Duration(minutes: 5),
      '20 minit ko timer': Duration(minutes: 20),
      '20 min ko timer laga': Duration(minutes: 20),
      '15 min timer pls': Duration(minutes: 15),
    };
    lengths.forEach((text, length) => expectStart(text, length, ''));
    expectStart(
      'timer for 2 hours and 15 minutes for the roast',
      const Duration(minutes: 135),
      'Roast',
    );
    expectStart('add 5 min timer for eggs', const Duration(minutes: 5), 'Eggs');
  });

  test('two lengths are two timers', () {
    for (final text in <String>[
      'set two timers 5 min and 10 min',
      'a 5 min timer and a 10 min timer',
    ]) {
      final result = parse(text);
      expect(result, isA<Several>(), reason: text);
      expect(
        (result as Several).results.cast<StartTimer>().map((t) => t.length),
        const <Duration>[Duration(minutes: 5), Duration(minutes: 10)],
        reason: text,
      );
    }
  });

  test('a sentence that only mentions a timer never starts one', () {
    for (final text in <String>[
      'set timer at 7 am',
      'start timer as usual',
      'remind me to set a 20 min timer',
      'remind me to buy a timer in 20 minutes',
      'the timer in the kitchen broke 20 minutes ago',
      'I spent 20 minutes fixing the timer',
      'spent 300 on a timer',
      'log habit timer 20 min',
      'work for 25 minutes with a timer every day',
      'remember that my microwave timer is 20 min',
      'delete the reminder about the timer',
      'buy an egg timer tomorrow at 5 pm',
    ]) {
      expect(parse(text), isNot(isA<StartTimer>()), reason: text);
      expect(parse(text), isNot(isA<ChangeTimer>()), reason: text);
    }
  });

  test('more ways to change and ask', () {
    expect((parse('cancel all timers') as ChangeTimer).all, isTrue);
    expect((parse('stop the timer') as ChangeTimer).all, isFalse);
    const five = Duration(minutes: 5);
    expectChange(
      'give me 5 more minutes on the timer',
      TimerChangeKind.addTime,
      amount: five,
    );
    expectChange(
      'extend the rice timer by 5 min',
      TimerChangeKind.addTime,
      name: 'Rice',
      amount: five,
    );
    expectQuestion('is my microwave timer done', 'Microwave');
    // Without the word timer only a timer that is going counts.
    expect(parse('how long is left on my essay'), isNot(isA<TimerQuestion>()));
    expect(
      parse('how much time left for the exam'),
      isNot(isA<TimerQuestion>()),
    );
  });

  test('a bare length answer is read as minutes', () {
    expect(parseTimerLength('10'), const Duration(minutes: 10));
    expect(parseTimerLength('10 min'), const Duration(minutes: 10));
    expect(parseTimerLength('half an hour'), const Duration(minutes: 30));
    expect(parseTimerLength('1 hour 30 min'), const Duration(minutes: 90));
    expect(parseTimerLength('hello'), isNull);
  });
}
