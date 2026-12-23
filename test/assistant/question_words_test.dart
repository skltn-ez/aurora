import 'package:aurora/assistant/question_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isOnlyQuestion', () {
    const questions = <String>[
      "What's for tomorrow?",
      'whats for tomorrow',
      'Do I have anything on Friday',
      'Anything tomorrow?',
      'Gym at 5?',
      'What do I have today?',
      'what is next',
      'How much is left',
      'When is my dentist appointment',
      'Who is calling',
      'Which task is first',
      'Why is that',
      'Is it late',
      'Are there any tasks today',
      'Have I got a call today',
      'Hey, what’s tomorrow',
      'What is next?',
      'Anything on Friday?',
      'Where is my meeting',
      'So what is next',
    ];

    for (final text in questions) {
      test('"$text" is a question', () {
        expect(isOnlyQuestion(text), isTrue, reason: text);
      });
    }

    const others = <String>[
      'Can you move gym to 5?',
      'Could you add milk',
      'Add milk',
      'move gym to 5',
      "What's tomorrow and move gym to 5",
      'How about adding milk',
      'What about dinner',
      'remind me to call sam at 3 pm',
      'Delete call mum',
      'Undo last',
      'Mark gym done',
      'What is next? add milk',
      'What is next, add milk',
      'What is next then delete it',
    ];

    for (final text in others) {
      test('"$text" is not only a question', () {
        expect(isOnlyQuestion(text), isFalse, reason: text);
      });
    }

    test('nothing at all is not a question', () {
      expect(isOnlyQuestion(''), isFalse);
      expect(isOnlyQuestion('   '), isFalse);
      expect(isOnlyQuestion('?!.'), isFalse);
    });

    test('every sentence must be a question', () {
      expect(isOnlyQuestion('What is next? Anything tomorrow?'), isTrue);
      expect(isOnlyQuestion('What is next? Add milk'), isFalse);
    });
  });
}
