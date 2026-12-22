// "in today", "by tomorrow": the small word before a time is not part of the
// title, unless the verb needs it.
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Tuesday, 8 am.
final _now = DateTime(2026, 12, 22, 8);

void main() {
  const cases = <(String, String, String, String?)>[
    ('submit my essay in today', 'submit my essay', '2026-12-22', null),
    ('submit my essay in 9 am', 'submit my essay', '2026-12-22', '9:0'),
    ('submit my essay in at 9 am', 'submit my essay', '2026-12-22', '9:0'),
    ('submit my essay in tonight', 'submit my essay', '2026-12-22', '20:0'),
    ('submit my essay in dec 25', 'submit my essay', '2026-12-25', null),
    ('submit my essay in monday', 'submit my essay', '2026-12-28', null),
    ('submit my essay by today 9 am', 'submit my essay', '2026-12-22', '9:0'),
    ('submit my essay by tomorrow', 'submit my essay', '2026-12-23', null),
    (
      'submit my essay in december 25 at 5 pm',
      'submit my essay',
      '2026-12-25',
      '17:0',
    ),
    ('submit my essay in 1hr', 'submit my essay', '2026-12-22', '9:0'),
    ('submit my essay in 3 days time', 'submit my essay', '2026-12-25', null),
    // These keep their small word.
    ('hand the essay in tomorrow', 'hand the essay in', '2026-12-23', null),
    ('check in tomorrow', 'check in', '2026-12-23', null),
    ('drop by at 5 pm', 'drop by', '2026-12-22', '17:0'),
    (
      'turn the heating on at 6 pm',
      'turn the heating on',
      '2026-12-22',
      '18:0',
    ),
    ('meet sam in thamel tomorrow', 'meet sam in thamel', '2026-12-23', null),
  ];
  for (final (String text, String title, String day, String? time) in cases) {
    test(text, () {
      final LocalAgentResult r = LocalAgent.parse(text, _now);
      expect(r, isA<AddTask>());
      r as AddTask;
      expect(r.title, title);
      expect(r.day.toString().substring(0, 10), day);
      expect(r.time == null ? null : '${r.time!.hour}:${r.time!.minute}', time);
    });
  }
}
