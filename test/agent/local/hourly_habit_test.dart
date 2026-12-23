import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text) =>
    LocalAgent.parse(text, clock, const LocalAgentContext());

String hm(LocalTime? t) =>
    t == null ? '-' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('AddHabit with a gap through the day', () {
    final List<(String, int, String, int)> cases = <(String, int, String, int)>[
      ('drink water every hour', 60, '8:00', 1320),
      ('drink water every one hour', 60, '8:00', 1320),
      ('drink water hourly', 60, '8:00', 1320),
      ('drink water every 2 hours', 120, '8:00', 1320),
      ('drink water every two hours', 120, '8:00', 1320),
      ('drink water every 30 minutes', 30, '8:00', 1320),
      ('drink water every half hour', 30, '8:00', 1320),
      ('drink water every 10 minutes', 15, '8:00', 1320),
      ('drink water every hour from 9 am to 6 pm', 60, '9:00', 1080),
      ('drink water every hour between 9 and 6', 60, '9:00', 1080),
      ('drink water every hour from 9:30 am to 5:45 pm', 60, '9:30', 1065),
      ('drink water every hour until 6 pm', 60, '8:00', 1080),
      ('drink water every hour from 10 am', 60, '10:00', 1320),
      ('drink water every 2 hours starting at 9', 120, '9:00', 1320),
    ];

    for (final (String text, int every, String time, int until) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<AddHabit>(), reason: text);
        final AddHabit h = result as AddHabit;
        expect(h.name, 'Drink water');
        expect(h.kind, HabitKind.check);
        expect(h.repeat.type, RepeatType.daily);
        expect(h.everyMinutes, every);
        expect(hm(h.time), time);
        expect(h.untilMinutes, until);
      });
    }

    test('"Start a new habit to remind me to drink water every one hour '
        'daily"', () {
      final AddHabit h = p(
        'Start a new habit to remind me to drink water every one hour daily',
      ) as AddHabit;
      expect(h.name, 'Drink water');
      expect(h.kind, HabitKind.check);
      expect(h.repeat.type, RepeatType.daily);
      expect(h.everyMinutes, 60);
      expect(hm(h.time), '8:00');
      expect(h.untilMinutes, 1320);
    });

    test('"Start a new habit to remind me to drink water hourly"', () {
      final AddHabit h =
          p('Start a new habit to remind me to drink water hourly') as AddHabit;
      expect(h.name, 'Drink water');
      expect(h.kind, HabitKind.check);
      expect(h.repeat.type, RepeatType.daily);
      expect(h.everyMinutes, 60);
      expect(hm(h.time), '8:00');
      expect(h.untilMinutes, 1320);
    });

    test('"remind me to drink water every hour" is a habit, not a task', () {
      final LocalAgentResult result = p('remind me to drink water every hour');
      expect(result, isA<AddHabit>());
      final AddHabit h = result as AddHabit;
      expect(h.name, 'Drink water');
      expect(h.kind, HabitKind.check);
      expect(h.repeat.type, RepeatType.daily);
      expect(h.everyMinutes, 60);
      expect(hm(h.time), '8:00');
      expect(h.untilMinutes, 1320);
    });

    test('a name keeps no interval words', () {
      final AddHabit h = p('meditate every hour') as AddHabit;
      expect(h.name, 'Meditate');
      expect(h.everyMinutes, 60);
    });

    test('"in 1 hour" is still a one-time task', () {
      final LocalAgentResult result = p('remind me to call sam in 1 hour');
      expect(result, isA<AddTask>());
    });

    test('"remind me to stretch every day" is still a task', () {
      final LocalAgentResult result = p('remind me to stretch every day');
      expect(result, isA<AddTask>());
    });
  });
}
