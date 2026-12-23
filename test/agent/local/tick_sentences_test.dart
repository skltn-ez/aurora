import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Tuesday, 4 pm.
final DateTime _now = DateTime(2026, 12, 22, 16);

LocalAgentResult _parse(String text) => LocalAgent.parse(text, _now);

void main() {
  group('ticking a habit from Talk is a complete', () {
    const cases = <(String, String)>[
      ('tick Stretch at 7', 'Stretch at 7'),
      ('can u tick Stretch at 7 for me', 'Stretch at 7'),
      ('can you mark Stretch at 7 as done', 'Stretch at 7'),
      ('tick off water', 'water'),
      ('check off water please', 'water'),
      ('please mark water done for me', 'water'),
      ('mark water as done today', 'water'),
    ];
    for (final (String text, String words) in cases) {
      test('"$text"', () {
        final LocalAgentResult r = _parse(text);
        expect(r, isA<CompleteTask>(), reason: text);
        r as CompleteTask;
        expect(r.words, words);
        expect(r.refersBack, isFalse);
      });
    }

    test('"at 7" belongs to the name and never makes a task', () {
      final CompleteTask r = _parse('tick Stretch at 7') as CompleteTask;
      expect(r.words, 'Stretch at 7');
    });

    test('"check" without "off" and "check in" stay tasks', () {
      expect(_parse('check the oven at 6'), isA<AddTask>());
      expect(_parse('check in for my flight tomorrow'), isA<AddTask>());
    });
  });

  group('words that name nothing point back', () {
    const cases = <String>[
      'yeah mark it done',
      'mark it done',
      'yes tick it',
      'tick that',
      'ok done',
      'done with it',
      'mark that as done please',
    ];
    for (final String text in cases) {
      test('"$text"', () {
        final LocalAgentResult r = _parse(text);
        expect(r, isA<CompleteTask>(), reason: text);
        r as CompleteTask;
        expect(r.refersBack, isTrue);
        expect(r.words, '');
      });
    }
  });

  test('a leading "yeah" is dropped before a command', () {
    final AddTask r = _parse('yeah remind me to call sam at 5 pm') as AddTask;
    expect(r.title, 'call sam');
    expect(r.time, const LocalTime(17, 0));
  });

  test('noises and unclear questions are never a task', () {
    for (final String text in <String>[
      'Hugh?',
      'huh',
      'huh?',
      'what?',
      'What?',
    ]) {
      expect(_parse(text), isA<NotUnderstood>(), reason: text);
    }
  });
}
