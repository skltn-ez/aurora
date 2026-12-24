import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24, 9);

  test('food advice questions are marked for the AI', () {
    for (final text in <String>[
      'What should I have for lunch?',
      'What should I cook for dinner?',
      'Suggest something for lunch',
      'Any ideas for dinner?',
      'Can I eat this?',
      'What can I eat?',
      'What should I eat with 50 calories left?',
    ]) {
      final result = LocalAgent.parse(text, now);
      expect(result, isA<Question>(), reason: text);
      expect((result as Question).advice, isTrue, reason: text);
    }
  });

  test('food tracking questions stay with the built-in reader', () {
    for (final text in <String>[
      'How many calories are left today?',
      'How much food have I eaten?',
      'How many calories have I eaten?',
      'How much should I eat?',
    ]) {
      final result = LocalAgent.parse(text, now);
      expect(result, isA<Question>(), reason: text);
      expect((result as Question).advice, isFalse, reason: text);
    }
  });

  test('"have" alone does not make a question about food', () {
    for (final text in <String>[
      'How many tasks do I have?',
      'How much time do I have left?',
      'Should I have a meeting tomorrow?',
      'Can I have the day off?',
    ]) {
      final result = LocalAgent.parse(text, now);
      expect(
        result is Question && result.kind == QuestionKind.foodLeft,
        isFalse,
        reason: text,
      );
    }
  });
}
