// The sentence the phone recognition path hands to the local agent after
// hearing "watch scooter" for "wash scooter".
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tuesday 22 December 2026, 7:45 pm.
final DateTime _now = DateTime(2026, 12, 22, 19, 45);

void main() {
  test('heard reminder becomes wash scooter tomorrow at 1 pm', () {
    final LocalAgentResult r = LocalAgent.parse(
      'Reminder to wash scooter at 1 pm tomorrow',
      _now,
    );
    expect(r, isA<AddTask>());
    r as AddTask;
    expect(r.title, 'wash scooter');
    expect(
      '${r.day.year}-${r.day.month.toString().padLeft(2, '0')}-'
          '${r.day.day.toString().padLeft(2, '0')}',
      '2026-12-23',
    );
    expect(r.time, const LocalTime(13, 0));
  });
}
