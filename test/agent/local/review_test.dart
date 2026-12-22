// Everyday phrases from review. Fix the parser, not this file.
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Tuesday, 4 pm.
final _now = DateTime(2026, 12, 22, 16);

LocalAgentResult _parse(String text) => LocalAgent.parse(text, _now);

void main() {
  const tasks = <(String, String, String, String?)>[
    (
      'call the dentist tomorrow at half past 3',
      'call the dentist',
      '2026-12-23',
      '15:30',
    ),
    ('wake me up at 5 tomorrow', 'wake me up', '2026-12-23', '05:00'),
    ('dentist on friday 10am', 'dentist', '2026-12-25', '10:00'),
    (
      'remind me to take out the bins every thursday night',
      'take out the bins',
      '2026-12-24',
      '21:00',
    ),
    ('remind me about the 5 oclock meeting', 'meeting', '2026-12-22', '17:00'),
    ("remind me about the 5 o'clock meeting", 'meeting', '2026-12-22', '17:00'),
    ('submit report by friday', 'submit report', '2026-12-25', null),
    ('gym at 6 in the morning tomorrow', 'gym', '2026-12-23', '06:00'),
    ('tea at 8 in the evening', 'tea', '2026-12-22', '20:00'),
    (
      'at 9 tonight remind me to charge my phone',
      'charge my phone',
      '2026-12-22',
      '21:00',
    ),
    (
      'remind me on 25 dec at 8 to wish Sita',
      'wish Sita',
      '2026-12-25',
      '08:00',
    ),
    (
      'remind me on december 25th to wish Sita',
      'wish Sita',
      '2026-12-25',
      '09:00',
    ),
    ('call the bank on 3 jan', 'call the bank', '2027-01-03', null),
    (
      'remind me tomorrow at quarter to 7 to leave',
      'leave',
      '2026-12-23',
      '06:45',
    ),
  ];
  for (final (text, title, day, time) in tasks) {
    test('task: $text', () {
      final r = _parse(text);
      expect(r, isA<AddTask>());
      r as AddTask;
      expect(r.title, title);
      expect(r.day.toString().substring(0, 10), day);
      expect(r.time?.toString(), time);
    });
  }

  test('a lead time said out loud is used', () {
    final r = _parse('remind me 30 minutes before my 6pm class') as AddTask;
    expect(r.title, 'class');
    expect(r.time.toString(), '18:00');
    expect(r.leadMinutes, 30);
  });

  test('"in 5 minutes" rings then, not 10 minutes early', () {
    final r = _parse('remind me in 5 minutes to check the oven') as AddTask;
    expect(r.leadMinutes, 0);
  });

  const spending = <(String, int, String)>[
    ('spent 2 lakh on a bike', 20000000, 'bike'),
    ('spent rs. 1.5k on fuel', 150000, 'fuel'),
    ('spent 1.25 lakh on a laptop', 12500000, 'laptop'),
    ('250 for momo', 25000, 'momo'),
    ('lunch cost me 450', 45000, 'lunch'),
    ('taxi 300', 30000, 'taxi'),
  ];
  for (final (text, minor, note) in spending) {
    test('spending: $text', () {
      final r = _parse(text);
      expect(r, isA<AddSpending>());
      expect((r as AddSpending).amountMinorUnits, minor);
      expect(r.note.toLowerCase(), contains(note));
    });
  }

  test('momo and taxi land in sensible categories', () {
    expect((_parse('250 for momo') as AddSpending).category, 'Eating out');
    expect((_parse('taxi 300') as AddSpending).category, 'Transport');
  });

  test('water goes to a water habit when there is one', () {
    final r = LocalAgent.parse(
      'i drank 2 glasses of water',
      _now,
      const LocalAgentContext(habitNames: ['Drink water']),
    );
    expect(r, isA<LogHabit>());
    expect((r as LogHabit).habit, 'Drink water');
    expect(r.amount, 2);
  });

  test('questions are not meals or tasks', () {
    expect(
      (_parse('how much can i still eat today') as Question).kind,
      QuestionKind.foodLeft,
    );
    for (final s in ['how much did I eat', 'what should I have for dinner']) {
      expect(_parse(s), isNot(isA<AddMeal>()), reason: s);
    }
  });

  test('finished something means done', () {
    expect((_parse('i finished the report') as CompleteTask).words, 'report');
  });

  test('food opinions are about food', () {
    expect(
      (_parse('remember I hate mushrooms') as RememberFact).topic,
      FactTopic.food,
    );
  });

  test('a PIN alone is refused, not echoed', () {
    expect(_parse('my pin is 4821'), isA<RefusedSecret>());
  });

  test('commands about existing things do not become new tasks', () {
    for (final s in [
      'snooze it',
      'cancel my 6pm reminder',
      'change my calorie goal to 2000',
    ]) {
      expect(_parse(s), isA<NotUnderstood>(), reason: s);
    }
    expect(_parse('delete my last task'), isA<DeleteLast>());
    expect(_parse('undo that'), isA<UndoLast>());
    expect(_parse('move gym to 7'), isA<ChangeTask>());
  });

  test('an unknown dish is not swapped for a different food', () {
    final r = _parse('ate a dragon fruit smoothie bowl') as AddMeal;
    expect(r.items.single.isKnown, isFalse);
    expect(r.items.single.name, contains('dragon fruit'));
  });
}
