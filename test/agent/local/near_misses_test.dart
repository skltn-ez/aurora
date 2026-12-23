import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sentences that look like something else: a time that is none, a follow-up
/// that is a task, a tax that is no income.
const List<(String, String)> _cases = <(String, String)>[
  ('weekly report on friday at 5', 'AddTask|weekly report'),
  ('monthly rent on 1st at 9 am', 'AddTask|monthly rent'),
  ('i got to call mom at 5 pm', 'AddTask|got to call mom'),
  ('got to renew passport tomorrow', 'AddTask|got to renew passport'),
  ('income tax return tomorrow at 3 pm', 'AddTask|income tax return'),
  ('meet at five guys tomorrow', 'AddTask|meet at five guys'),
  (
    'remind me to look at for sale houses tomorrow',
    'AddTask|look at for sale houses',
  ),
  (
    'remind me to wait for pm office call tomorrow',
    'AddTask|wait for pm office call',
  ),
  (
    'remind me to buy food for days before the trip',
    'AddTask|buy food for days before the trip',
  ),
  ('call dad at for tomorrow', 'AddTask|call dad'),
  ('call dad at too pm', 'AddTask|call dad'),
  ('fix this chair tomorrow', 'AddTask|fix this chair'),
  ('make it 6', 'NotUnderstood|'),
  ('change that to 7', 'NotUnderstood|'),
  ('log my habit water', 'LogHabit|'),
  ('i drink tea every day', 'AddHabit|I drink tea'),
  ('i spent a lot today', 'NotUnderstood|'),
];

String _short(LocalAgentResult result) => switch (result) {
  AddTask(:final title) => 'AddTask|$title',
  AddHabit(:final name) => 'AddHabit|$name',
  _ => '${result.runtimeType}|',
};

void main() {
  for (final (String text, String expected) in _cases) {
    test(text, () {
      final LocalAgentResult result = LocalAgent.parse(
        text,
        DateTime.utc(2025, 12, 22, 9),
      );
      expect(_short(result), expected);
    });
  }
}
