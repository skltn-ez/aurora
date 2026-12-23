import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text, [LocalAgentContext? context]) =>
    LocalAgent.parse(text, clock, context ?? const LocalAgentContext());

String hm(LocalTime? t) =>
    t == null ? '-' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('named habit forms', () {
    test('Add new habit named Gym and it repeats daily at 6 pm', () {
      final r = p('Add new habit named Gym and it repeats daily at 6 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Gym');
      expect(h.kind, HabitKind.check);
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '18:00');
    });

    test('Add a habit called Gym every day at 6 pm', () {
      final r = p('Add a habit called Gym every day at 6 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Gym');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '18:00');
    });

    test(
      'Create a new habit named Read that repeats every weekday at 9 pm',
      () {
        final r = p(
          'Create a new habit named Read that repeats every weekday at 9 pm',
        );
        expect(r, isA<AddHabit>());
        final h = r as AddHabit;
        expect(h.name, 'Read');
        expect(h.kind, HabitKind.check);
        expect(h.repeat.type, RepeatType.weekdays);
        expect(hm(h.time), '21:00');
      },
    );

    test('Add habit gym, repeat every monday and friday at 7 am', () {
      final r = p('Add habit gym, repeat every monday and friday at 7 am');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Gym');
      expect(h.repeat.type, RepeatType.weekly);
      expect(h.repeat.days, {1, 5});
      expect(hm(h.time), '7:00');
    });

    test('Add new habit gym and set the time to 6 pm', () {
      final r = p('Add new habit gym and set the time to 6 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Gym');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '18:00');
    });

    test('Add a habit called "Read and rest" daily at 9 pm', () {
      final r = p('Add a habit called "Read and rest" daily at 9 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Read and rest');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '21:00');
    });

    test('lower case named habit', () {
      final r = p('add a habit named gym every day at 6 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Gym');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '18:00');
    });

    test('called without habit word uses routine', () {
      final r = p('Create a routine called Stretch every morning');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Stretch');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '8:00');
    });
  });

  group('named task forms', () {
    test('Add new task named Gym and it repeats daily at 6 pm', () {
      final r = p('Add new task named Gym and it repeats daily at 6 pm');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'Gym');
      expect(t.repeat.type, RepeatType.daily);
      expect(hm(t.time), '18:00');
    });

    test('Add a task called Call the bank tomorrow at 11', () {
      final r = p('Add a task called Call the bank tomorrow at 11');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'Call the bank');
      expect(t.day, DateTime.utc(2025, 12, 23));
      expect(hm(t.time), '11:00');
    });

    test('Remind me about a task named Pay rent on Friday at 10 am', () {
      final r = p('Remind me about a task named Pay rent on Friday at 10 am');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'Pay rent');
      expect(t.day, DateTime.utc(2025, 12, 26));
      expect(hm(t.time), '10:00');
    });

    test('capitalized task named form', () {
      final r = p('Create A New Task Named Gym And It Repeats Daily At 6 PM');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'Gym');
      expect(t.repeat.type, RepeatType.daily);
      expect(hm(t.time), '18:00');
    });
  });

  group('name keeps inner words (point 3)', () {
    test('Add task call mum at 6', () {
      final r = p('Add task call mum at 6');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'call mum');
      expect(hm(t.time), '18:00');
    });

    test('Remind me to buy the book called Dune tomorrow', () {
      final r = p('Remind me to buy the book called Dune tomorrow');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'buy the book called Dune');
      expect(t.day, DateTime.utc(2025, 12, 23));
    });

    test('Add a habit called Repeat after me every day', () {
      final r = p('Add a habit called Repeat after me every day');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(h.name, 'Repeat after me');
      expect(h.repeat.type, RepeatType.daily);
    });

    test('Add task name the puppy tomorrow', () {
      final r = p('Add task name the puppy tomorrow');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(t.title, 'name the puppy');
      expect(t.day, DateTime.utc(2025, 12, 23));
    });
  });

  group('chat marks cover only the name', () {
    test('habit named/called marks title only', () {
      final r = p('Add new habit named Gym and it repeats daily at 6 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(
        h.spans.title!.textIn(
          'Add new habit named Gym and it repeats daily at 6 pm',
        ),
        'Gym',
      );
    });

    test('task named/called marks title only', () {
      final r = p('Add a task called Call the bank tomorrow at 11');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(
        t.spans.title!.textIn('Add a task called Call the bank tomorrow at 11'),
        'Call the bank',
      );
    });

    test('quoted name marks only inner name', () {
      final r = p('Add a habit called "Read and rest" daily at 9 pm');
      expect(r, isA<AddHabit>());
      final h = r as AddHabit;
      expect(
        h.spans.title!.textIn(
          'Add a habit called "Read and rest" daily at 9 pm',
        ),
        'Read and rest',
      );
    });

    test('name the puppy marks title only', () {
      final r = p('Add task name the puppy tomorrow');
      expect(r, isA<AddTask>());
      final t = r as AddTask;
      expect(
        t.spans.title!.textIn('Add task name the puppy tomorrow'),
        'name the puppy',
      );
    });
  });
}
