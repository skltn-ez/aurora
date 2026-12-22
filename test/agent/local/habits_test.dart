import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text, [LocalAgentContext? context]) =>
    LocalAgent.parse(text, clock, context ?? const LocalAgentContext());

String hm(LocalTime? t) =>
    t == null ? '-' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('AddHabit', () {
    final List<(String, void Function(AddHabit))> cases =
        <(String, void Function(AddHabit))>[
          (
            'read 10 pages every night',
            (AddHabit h) {
              expect(h.name, 'Read');
              expect(h.kind, HabitKind.count);
              expect(h.goal, 10);
              expect(h.unit, 'pages');
              expect(h.repeat.type, RepeatType.daily);
              expect(hm(h.time), '21:00');
            },
          ),
          (
            'drink 8 glasses of water daily',
            (AddHabit h) {
              expect(h.name, 'Drink water');
              expect(h.kind, HabitKind.count);
              expect(h.goal, 8);
              expect(h.unit, 'glasses');
              expect(h.repeat.type, RepeatType.daily);
            },
          ),
          (
            'walk 10000 steps every day',
            (AddHabit h) {
              expect(h.name, 'Walk');
              expect(h.kind, HabitKind.steps);
              expect(h.goal, 10000);
              expect(h.unit, 'steps');
            },
          ),
          (
            'meditate every morning',
            (AddHabit h) {
              expect(h.name, 'Meditate');
              expect(h.kind, HabitKind.check);
              expect(h.repeat.type, RepeatType.daily);
              expect(hm(h.time), '8:00');
            },
          ),
          (
            'stretch every weekday',
            (AddHabit h) {
              expect(h.name, 'Stretch');
              expect(h.kind, HabitKind.check);
              expect(h.repeat.type, RepeatType.weekdays);
            },
          ),
          (
            'go to gym every mon and fri at 6',
            (AddHabit h) {
              expect(h.name, 'Go to gym');
              expect(h.repeat.type, RepeatType.weekly);
              expect(h.repeat.days, {1, 5});
              expect(hm(h.time), '18:00');
            },
          ),
          (
            'track my water intake',
            (AddHabit h) {
              expect(h.name, 'Water intake');
              expect(h.kind, HabitKind.check);
            },
          ),
          (
            'i want to read every night',
            (AddHabit h) {
              expect(h.name, 'Read');
              expect(h.kind, HabitKind.check);
              expect(hm(h.time), '21:00');
            },
          ),
          (
            'read 20 pages every night at 10',
            (AddHabit h) {
              expect(h.goal, 20);
              expect(h.unit, 'pages');
              expect(hm(h.time), '22:00');
            },
          ),
          (
            'drink 2 litres of water every day',
            (AddHabit h) {
              expect(h.name, 'Drink water');
              expect(h.goal, 2);
              expect(h.unit, 'litres');
            },
          ),
          (
            'walk 5 km every morning',
            (AddHabit h) {
              expect(h.name, 'Walk');
              expect(h.goal, 5);
              expect(h.unit, 'km');
              expect(hm(h.time), '8:00');
            },
          ),
          (
            'new habit: floss daily',
            (AddHabit h) {
              expect(h.name, 'Floss');
              expect(h.repeat.type, RepeatType.daily);
            },
          ),
          (
            'i need to drink water every day',
            (AddHabit h) {
              expect(h.name, 'Drink water');
            },
          ),
          (
            'meditate for 10 minutes daily',
            (AddHabit h) {
              expect(h.name, 'Meditate');
              expect(h.goal, 10);
              expect(h.unit, 'minutes');
            },
          ),
          (
            'do 20 pushups every day',
            (AddHabit h) {
              expect(h.goal, 20);
              expect(h.unit, 'pushups');
            },
          ),
          (
            'practice guitar every tuesday and thursday',
            (AddHabit h) {
              expect(h.name, 'Practice guitar');
              expect(h.repeat.type, RepeatType.weekly);
              expect(h.repeat.days, {2, 4});
            },
          ),
          (
            'every day i want to stretch',
            (AddHabit h) {
              expect(h.name, 'Stretch');
            },
          ),
        ];

    for (final (String text, void Function(AddHabit) check) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<AddHabit>(), reason: text);
        check(result as AddHabit);
      });
    }

    test('"remind me to stretch every day" is a task', () {
      final LocalAgentResult result = p('remind me to stretch every day');
      expect(result, isA<AddTask>());
    });
  });

  group('LogHabit', () {
    final List<(String, String, double)> cases = <(String, String, double)>[
      ('log 8 glasses of water', 'Water', 8),
      ('i did yoga', 'Yoga', 1),
      ('walked 8000 steps', 'walk', 8000),
      ('record 30 minutes of meditation', 'Meditation', 30),
      ('log 5000 steps', 'Steps', 5000),
      ('i did 30 pushups', 'Pushups', 30),
      ('count 10 glasses today', 'Glasses', 10),
      ('log my run', 'Run', 1),
    ];
    for (final (String text, String habit, double amount) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<LogHabit>(), reason: text);
        final LogHabit log = result as LogHabit;
        expect(log.habit, habit);
        expect(log.amount, amount);
      });
    }

    test('uses a habit name from the context', () {
      const LocalAgentContext context = LocalAgentContext(
        habitNames: <String>['water'],
      );
      final LocalAgentResult result = p('log 8 glasses of water', context);
      expect(result, isA<LogHabit>());
      expect((result as LogHabit).habit, 'water');
    });
  });
}
