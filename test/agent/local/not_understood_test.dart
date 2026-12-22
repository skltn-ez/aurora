import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

/// Phrases the agent must not turn into actions.
const List<String> notUnderstood = <String>[
  '',
  '   ',
  'hello',
  'good morning',
  'hi there',
  'thanks',
  'thank you',
  'how are you',
  'what is the meaning of life',
  'tell me a joke',
  'do you like pizza',
  'i love pizza',
  'my back hurts',
  'the weather is nice today',
  'she sells seashells',
  'asdfghjkl',
  '12345',
  'call me maybe',
  'what time is it',
  'remind me',
  'add',
  'log',
  'done',
  'i think we should eat out tomorrow',
  'we should order pizza tonight',
  'maybe go for a run sometime',
  'the quick brown fox jumps over the lazy dog',
  'once upon a time there was a dragon',
  'this is a test',
];

void main() {
  for (final String text in notUnderstood) {
    if (text.trim().isEmpty) {
      continue;
    }
    test('"$text" is not understood', () {
      final LocalAgentResult result = LocalAgent.parse(text, clock);
      expect(result, isA<NotUnderstood>(), reason: '"$text" -> $result');
      expect((result as NotUnderstood).suggestion, isNotEmpty);
    });
  }

  test('empty input is not understood', () {
    expect(LocalAgent.parse('', clock), isA<NotUnderstood>());
    expect(LocalAgent.parse('   ', clock), isA<NotUnderstood>());
  });
}
