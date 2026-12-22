// Sentences exactly as the phone wrote them on 22 December 2026.
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime(2026, 12, 22, 21, 43);

void main() {
  for (final (String said, int hour) in const <(String, int)>[
    ('remind me to wash my scooter tomorrow at 1:00 a.m.', 1),
    ('remind me to wash my scooter tomorrow at 1:00 p.m.', 13),
    ('remind me to wash my scooter at 1 p.m. tomorrow', 13),
    ('remind me to wash my scooter tomorrow at 1 A.M', 1),
    ('remind me to wash my scooter tomorrow at 1:00 p. m.', 13),
  ]) {
    test(said, () {
      final AddTask r = LocalAgent.parse(said, _now) as AddTask;
      expect(r.title, 'wash my scooter');
      expect(r.time, LocalTime(hour, 0));
      expect((r.day.month, r.day.day), (12, 23));
      final AgentSpan title = r.spans.title!;
      expect(said.substring(title.start, title.end), 'wash my scooter');
    });
  }

  test('"to chapati" is two chapati', () {
    final AddMeal r =
        LocalAgent.parse('I just had to chapati', _now) as AddMeal;
    expect(r.items.single.name, 'chapati');
    expect(r.items.single.quantity, 2);
    expect(r.items.single.kcal, 240);
    final AddMeal more =
        LocalAgent.parse('I had two chapatis and dal', _now) as AddMeal;
    expect(more.items.first.quantity, 2);
    expect(more.hasUnknownItems, isFalse);
  });

  test('"to" before anything else is not a number', () {
    final LocalAgentResult r = LocalAgent.parse('I had to go home', _now);
    expect(r is AddMeal && !r.hasUnknownItems, isFalse);
  });
}
