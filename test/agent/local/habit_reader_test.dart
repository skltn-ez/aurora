import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

const LocalAgentContext withCoffee = LocalAgentContext(
  habitNames: <String>['Coffee'],
);
const LocalAgentContext withHabits = LocalAgentContext(
  habitNames: <String>['Coffee', 'Water'],
);

LocalAgentResult p(String text, [LocalAgentContext? context]) =>
    LocalAgent.parse(text, clock, context ?? const LocalAgentContext());

void main() {
  group('habit questions are not too greedy', () {
    const List<String> notQuestions = <String>[
      'how much coffee is too much',
      'how much water should I drink',
      'how many coffees yesterday',
      'how much coffee this week',
      'how is coffee made',
    ];

    test('questions about amounts, advice or another day are not read', () {
      for (final String text in notQuestions) {
        expect(p(text, withHabits), isNot(isA<HabitQuestion>()), reason: text);
      }
    });

    test('today, so far and ongoing habit questions are read', () {
      final List<(String, HabitQuestionKind)> cases =
          <(String, HabitQuestionKind)>[
            ('how many coffees', HabitQuestionKind.howMany),
            ('how many coffees today', HabitQuestionKind.howMany),
            ('how many coffees so far', HabitQuestionKind.howMany),
            ('how much water have I had', HabitQuestionKind.howMany),
            ('how is my coffee habit going', HabitQuestionKind.going),
            ('am I over my coffee limit', HabitQuestionKind.over),
          ];
      for (final (String text, HabitQuestionKind kind) in cases) {
        final LocalAgentResult result = p(text, withHabits);
        expect(result, isA<HabitQuestion>(), reason: text);
        expect((result as HabitQuestion).kind, kind, reason: text);
      }
    });
  });

  group('habit limits and notes', () {
    test('a new habit keeps its limit and note', () {
      final AddHabit limited =
          p('add a habit coffee, at most 2 cups a day') as AddHabit;
      expect(limited.name, 'Coffee');
      expect(limited.kind, HabitKind.count);
      expect(limited.goal, 2);
      expect(limited.unit, 'cups');
      expect(limited.atMost, isTrue);
      expect(limited.note, '');

      final AddHabit noted =
          p('add habit coffee max 2 cups, note: cut my caffeine') as AddHabit;
      expect(noted.name, 'Coffee');
      expect(noted.kind, HabitKind.count);
      expect(noted.goal, 2);
      expect(noted.unit, 'cups');
      expect(noted.atMost, isTrue);
      expect(noted.note, 'cut my caffeine');

      final AddHabit noteOnly =
          p('add habit coffee, note: cut my caffeine') as AddHabit;
      expect(noteOnly.name, 'Coffee');
      expect(noteOnly.kind, HabitKind.check);
      expect(noteOnly.atMost, isFalse);
      expect(noteOnly.note, 'cut my caffeine');
    });

    test('a limit sentence works with and without an existing habit', () {
      final ChangeHabit changed =
          p('limit coffee to 2 cups a day', withCoffee) as ChangeHabit;
      expect(changed.habit, 'Coffee');
      expect(changed.goal, 2);
      expect(changed.atMostChange, 'at_most');

      final AddHabit added = p('limit coffee to 2 cups a day') as AddHabit;
      expect(added.name, 'Coffee');
      expect(added.kind, HabitKind.count);
      expect(added.goal, 2);
      expect(added.unit, 'cups');
      expect(added.atMost, isTrue);
    });

    test('notes change, set and clear an existing habit', () {
      final ChangeHabit added = p(
        'add a note to coffee: cut my caffeine to 2 cups a day',
        withCoffee,
      ) as ChangeHabit;
      expect(added.habit, 'Coffee');
      expect(added.note, 'cut my caffeine to 2 cups a day');
      expect(added.clearNote, isFalse);

      final ChangeHabit set = p(
        'set the note of coffee to less is more',
        withCoffee,
      ) as ChangeHabit;
      expect(set.habit, 'Coffee');
      expect(set.note, 'less is more');

      final ChangeHabit removed =
          p('remove the note from coffee', withCoffee) as ChangeHabit;
      expect(removed.habit, 'Coffee');
      expect(removed.clearNote, isTrue);
    });

    test('my, the, habit and plurals still name the whole habit', () {
      expect(
        (p(
          'add a note to the coffee habit: drink less',
          withCoffee,
        ) as ChangeHabit).habit,
        'Coffee',
      );
      expect(
        (p(
          'add a note to coffees: drink less',
          withCoffee,
        ) as ChangeHabit).habit,
        'Coffee',
      );
      expect(
        (p(
          'limit the coffees to 2 cups a day',
          withCoffee,
        ) as ChangeHabit).habit,
        'Coffee',
      );
    });

    test('a habit name inside a longer phrase is left to the old reader', () {
      final LocalAgentResult result = p(
        'add a note to buy coffee: arabica',
        withCoffee,
      );
      expect(result, isNot(isA<ChangeHabit>()));
      expect(
        p('limit groceries to 200 a month'),
        isNot(anyOf(isA<ChangeHabit>(), isA<AddHabit>())),
      );
      expect(
        p('note: buy milk'),
        isNot(anyOf(isA<ChangeHabit>(), isA<AddHabit>())),
      );
    });
  });
}
