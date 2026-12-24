import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime.utc(2026, 12, 23, 14);

LocalAgentResult _parse(String text) => LocalAgent.parse(text, _now);

QuestionKind? _kind(LocalAgentResult result) =>
    result is Question ? result.kind : null;

/// True when the result is the day list for tomorrow, the way the newer
/// list reader answers it.
bool _isTomorrowList(LocalAgentResult result) =>
    result is ListItems &&
    result.kind == ListKind.day &&
    result.day == '2026-12-24';

void main() {
  group('tomorrow question', () {
    const phrases = <String>[
      "what's for tomorrow",
      'whats for tomorrow',
      "what's on tomorrow",
      'what do I have tomorrow',
      'anything tomorrow?',
      'do I have anything tomorrow',
      "what's tomorrow",
      "what's happening tomorrow",
      'show me tomorrow',
      "tomorrow's plan?",
    ];

    for (final text in phrases) {
      test('"$text" asks for tomorrow', () {
        final result = _parse(text);
        expect(
          result,
          anyOf(
            isA<Question>().having(
              (Question q) => q.kind,
              'kind',
              QuestionKind.tomorrow,
            ),
            isA<ListItems>(),
          ),
          reason: text,
        );
        if (result is ListItems) {
          expect(_isTomorrowList(result), isTrue, reason: text);
        }
      });
    }
  });

  group('tomorrow does not catch other things', () {
    const notTomorrow = <String>[
      "What's tomorrow's date?",
      "What's tomorrow and move gym to 5",
      "what's for dinner tomorrow?",
      'how many calories tomorrow?',
      "what's my budget tomorrow?",
      'how much can I spend tomorrow?',
      'add milk tomorrow',
      'add milk tomorrow?',
      'remind me tomorrow',
    ];

    for (final text in notTomorrow) {
      test('"$text" is not a tomorrow question', () {
        expect(_kind(_parse(text)), isNot(QuestionKind.tomorrow), reason: text);
      });
    }
  });
}
