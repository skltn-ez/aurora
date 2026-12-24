import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text) => LocalAgent.parse(text, clock);

void main() {
  group('memory facts', () {
    final List<(String, String, FactTopic)>
    cases = <(String, String, FactTopic)>[
      ("remember that I'm vegetarian", "You're vegetarian", FactTopic.food),
      ("remember that I don't eat meat", "You don't eat meat", FactTopic.food),
      (
        'remember that I am allergic to nuts',
        "You're allergic to nuts",
        FactTopic.food,
      ),
      (
        'remember that I prefer short answers',
        'You prefer short answers',
        FactTopic.talk,
      ),
      (
        'remember that my rent is due on the 1st',
        'Your rent is due on the 1st',
        FactTopic.money,
      ),
      ('remember that I wake up at 6', 'You wake up at 6', FactTopic.routine),
      (
        'please remember that I take insulin',
        'You take insulin',
        FactTopic.routine,
      ),
      (
        'remember this: I hate loud noises',
        'You hate loud noises',
        FactTopic.routine,
      ),
    ];
    for (final (String text, String fact, FactTopic topic) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<RememberFact>(), reason: text);
        final RememberFact remember = result as RememberFact;
        expect(remember.text, fact);
        expect(remember.topic, topic);
      });
    }

    test('"forget that I\'m vegetarian"', () {
      final ForgetFact forget = p("forget that I'm vegetarian") as ForgetFact;
      expect(forget.text, "You're vegetarian");
    });

    test('"forget about my coffee habit"', () {
      final ForgetFact forget = p('forget about my coffee habit') as ForgetFact;
      expect(forget.text, 'Your coffee habit');
    });
  });

  group('refused secrets', () {
    final List<(String, SecretKind)> cases = <(String, SecretKind)>[
      ('remember my wifi password is hunter2', SecretKind.password),
      ('remember that my password is hunter2', SecretKind.password),
      ('remember that my PIN is 4321', SecretKind.pin),
      (
        'remember that my card number is 4111 1111 1111 1111',
        SecretKind.cardNumber,
      ),
      ('remember that my card is 4111111111111111', SecretKind.cardNumber),
      ('remember that my api key is sk-live-123', SecretKind.apiKey),
      ('remember that my cvv is 123', SecretKind.cardNumber),
    ];
    for (final (String text, SecretKind kind) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<RefusedSecret>(), reason: text);
        expect((result as RefusedSecret).kind, kind);
        // The secret itself must never appear in the result.
        expect(result.toString(), isNot(contains('hunter2')));
        expect(result.toString(), isNot(contains('4321')));
        expect(result.toString(), isNot(contains('4111')));
        expect(result.toString(), isNot(contains('sk-live')));
      });
    }
  });

  group('questions', () {
    final List<(String, QuestionKind)> cases = <(String, QuestionKind)>[
      ("what's next?", QuestionKind.whatsNext),
      ('whats next', QuestionKind.whatsNext),
      ('what is next', QuestionKind.whatsNext),
      ("what's my schedule", QuestionKind.whatsNext),
      ("what's left today?", QuestionKind.today),
      ('anything due today', QuestionKind.today),
      ('how much food is left', QuestionKind.foodLeft),
      ('how many calories do I have left', QuestionKind.foodLeft),
      ("what's my budget", QuestionKind.budgetLeft),
      ('how much did I spend this week', QuestionKind.budgetLeft),
      ('how was my week', QuestionKind.weekSummary),
      ('weekly summary', QuestionKind.weekSummary),
    ];
    for (final (String text, QuestionKind kind) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<Question>(), reason: text);
        expect((result as Question).kind, kind);
      });
    }

    test('day and spending requests become lists', () {
      const dayDate = '2025-12-22';
      final List<(String, ListKind, String)> lists =
          <(String, ListKind, String)>[
            ("what's on today?", ListKind.day, dayDate),
            ('what do I have today', ListKind.day, dayDate),
            ('what did I spend yesterday', ListKind.spending, '2025-12-21'),
          ];
      for (final (String text, ListKind kind, String day) in lists) {
        final LocalAgentResult result = p(text);
        expect(result, isA<ListItems>(), reason: text);
        final ListItems list = result as ListItems;
        expect(list.kind, kind, reason: text);
        expect(list.day, day, reason: text);
      }
    });

    test('"what do you know about me" lists facts', () {
      expect(p('what do you know about me'), isA<ListFacts>());
    });

    test('"what do you remember" lists facts', () {
      expect(p('what do you remember'), isA<ListFacts>());
    });

    test('"show me my memories" lists facts', () {
      expect(p('show me my memories'), isA<ListFacts>());
    });
  });
}
