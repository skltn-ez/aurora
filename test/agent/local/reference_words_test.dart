import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/local/src/reference_words.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2026, 12, 23, 9);

void main() {
  group('pointsAtEarlierMessage', () {
    const List<String> refersToEarlier = <String>[
      'add it',
      'add it as income',
      'add them',
      'add those',
      'save that as a task',
      'log this as spending',
      'make it an expense',
      'remind me about it',
      'put that in food',
    ];

    for (final String sentence in refersToEarlier) {
      test('recognizes "$sentence" and capitals', () {
        expect(pointsAtEarlierMessage(sentence), isTrue);
        expect(pointsAtEarlierMessage(sentence.toUpperCase()), isTrue);
      });
    }

    const List<String> selfContained = <String>[
      'add that blue folder',
      'remind me that the shop closes at 5',
      'remember that I like tea',
      'remind me to do it tomorrow',
      "add this week's shopping",
      'move it to 5 and delete it',
      'delete it',
      'move it to 5',
    ];

    for (final String sentence in selfContained) {
      test('does not recognize "$sentence" or capitals', () {
        expect(pointsAtEarlierMessage(sentence), isFalse);
        expect(pointsAtEarlierMessage(sentence.toUpperCase()), isFalse);
      });
    }
  });

  test('reference commands ask for a self-contained message', () {
    final result = LocalAgent.parse('add it as income', clock);

    expect(result, isA<NotUnderstood>());
    expect(
      (result as NotUnderstood).suggestion,
      'What should I add? Say it in one message, such as "2000 income '
      'from my brother".',
    );
  });

  group('conflicting amount scales', () {
    const Map<String, String> unclear = <String, String>{
      'received 2000 thousand': 'Did you mean 2,000 or 2,000,000?',
      'received 5000 k': 'Did you mean 5,000 or 5,000,000?',
      'received 3000 lakh': 'Did you mean 3,000 or 300,000,000?',
    };

    for (final MapEntry<String, String> example in unclear.entries) {
      test('asks about "${example.key}"', () {
        final result = LocalAgent.parse(example.key, clock);
        expect(result, isA<NotUnderstood>());
        expect((result as NotUnderstood).suggestion, example.value);
      });
    }

    for (final String example in <String>[
      'received 20 thousand',
      'received 1.5 lakh',
      'received 500k',
    ]) {
      test('keeps "$example" as a valid amount', () {
        expect(LocalAgent.parse(example, clock), isA<AddIncome>());
      });
    }
  });
}
