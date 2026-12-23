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
  ('look at two flats tomorrow', 'AddTask|look at two flats'),
  ('look at one more house on friday', 'AddTask|look at one more house'),
  ('change that bulb tomorrow at 6 pm', 'AddTask|change that bulb'),
  ('look at that', 'NotUnderstood|'),
  ('move the dentist tomorrow at 5 pm', 'NotUnderstood|'),
  ('change the meeting tomorrow at 5 pm', 'NotUnderstood|'),
  ('change my dentist appointment tomorrow', 'NotUnderstood|'),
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

  // The day and time each chore keeps: a bare day has no clock time, and a
  // stated clock time is the evening the user meant.
  final List<(String, String, DateTime, LocalTime?)> timed =
      <(String, String, DateTime, LocalTime?)>[
        (
          'look at two flats tomorrow',
          'look at two flats',
          DateTime.utc(2025, 12, 23),
          null,
        ),
        (
          'look at one more house on friday',
          'look at one more house',
          DateTime.utc(2025, 12, 26),
          null,
        ),
        (
          'change that bulb tomorrow at 6 pm',
          'change that bulb',
          DateTime.utc(2025, 12, 23),
          LocalTime(18, 0),
        ),
      ];
  for (final (String text, String title, DateTime day, LocalTime? time)
      in timed) {
    test('$text keeps its day and time', () {
      final AddTask task =
          LocalAgent.parse(text, DateTime.utc(2025, 12, 22, 9)) as AddTask;
      expect(task.title, title);
      expect(task.day, day);
      expect(task.time, time);
    });
  }
}
