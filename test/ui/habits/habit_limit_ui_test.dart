// A limit habit says "1 of at most 2 glasses" and, once over, "4 glasses, 2
// over your limit" in the warning colour. It never shows a success tick. Its
// note shows on the Habits page and in its sheet, never on Today, and a log
// over the goal explains itself in the toast.
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_form_fields.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

Future<Habit> _limitHabit(
  Env env, {
  int goal = 2,
  String name = 'Cups',
  String note = 'cut my caffeine to 2 cups a day',
  int? value,
}) async {
  final Habit habit = await env.habits.createHabit(
    name: name,
    kind: 'count',
    goal: goal,
    unit: 'glasses',
    atMost: true,
    note: note,
  );
  if (value != null) {
    await env.habits.setEntry(
      habitId: habit.id,
      day: habitTestDay,
      value: value,
    );
  }
  return habit;
}

Color? _textColor(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

void main() {
  testWidgets('the form defaults to At least and saves At most with a note', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New habit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Coffee');
    await tester.pump();
    await tester.tap(find.text('Count'));
    await tester.pumpAndSettle();

    expect(find.text('At least'), findsOneWidget);
    expect(find.text('At most'), findsOneWidget);
    // The gap switch only shows for a repeating reminder.
    expect(find.text('Tell me about long gaps'), findsNothing);

    await tester.tap(find.text('At most'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(HabitNoteField));
    await tester.enterText(
      find.descendant(
        of: find.byType(HabitNoteField),
        matching: find.byType(TextField),
      ),
      'cut my caffeine',
    );
    await tester.pump();

    await tester.tap(find.text('Add a time'));
    await tester.pump();
    await tester.tap(find.text('Repeat'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tell me about long gaps'));
    expect(find.text('Tell me about long gaps'), findsOneWidget);
    await tester.tap(find.byType(AuroraSwitch));
    await tester.pump();

    final Finder save = find.text('Add habit');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.atMost, isTrue);
    expect(habit.note, 'cut my caffeine');
    expect(habit.gapNudge, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the note is cut to 200 characters', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New habit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Coffee');
    await tester.pump();
    await tester.tap(find.text('Count'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(HabitNoteField));
    await tester.enterText(
      find.descendant(
        of: find.byType(HabitNoteField),
        matching: find.byType(TextField),
      ),
      'a' * 250,
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Add habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add habit'));
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.note.length, 200);
    // "At least" is the default.
    expect(habit.atMost, isFalse);
  });

  testWidgets('a limit habit shows its note on the Habits page, not Today', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _limitHabit(env, value: 1);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    expect(find.text('1 of at most 2 glasses'), findsOneWidget);
    expect(find.text('cut my caffeine to 2 cups a day'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.text('cut my caffeine to 2 cups a day'))
          .maxLines,
      3,
    );
    expect(find.text('Done'), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.pumpWidget(
      habitApp(env, const SingleChildScrollView(child: TodayHabitsSection())),
    );
    await tester.pumpAndSettle();
    expect(find.text('cut my caffeine to 2 cups a day'), findsNothing);
    expect(find.text('1 of at most 2 glasses'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('over the limit is warning coloured and never a tick', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _limitHabit(env, value: 4);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    expect(find.text('4 glasses, 2 over your limit'), findsOneWidget);
    expect(
      _textColor(tester, '4 glasses, 2 over your limit'),
      AuroraColors.light.red,
    );
    expect(find.text('Done'), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.pumpWidget(
      habitApp(env, const SingleChildScrollView(child: TodayHabitsSection())),
    );
    await tester.pumpAndSettle();
    expect(find.text('4 glasses, 2 over your limit'), findsOneWidget);
    expect(
      _textColor(tester, '4 glasses, 2 over your limit'),
      AuroraColors.light.red,
    );
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('the side-by-side Today row warns without a tick', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _limitHabit(env, value: 4);
    await env.settings.setString(SettingKeys.habitView, 'row');

    await tester.pumpWidget(
      habitApp(env, const SingleChildScrollView(child: TodayHabitsSection())),
    );
    await tester.pumpAndSettle();
    expect(find.text('4, 2 over'), findsOneWidget);
    expect(_textColor(tester, '4, 2 over'), AuroraColors.light.red);
    expect(find.text('Done'), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('the sheet shows the note and the limit value', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _limitHabit(env, value: 1);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel(RegExp('^${habit.name}, .*Details')),
    );
    await tester.pumpAndSettle();
    // The card behind the sheet keeps its own copy too.
    expect(find.text('cut my caffeine to 2 cups a day'), findsNWidgets(2));
    expect(find.text('1 of at most 2 glasses'), findsNWidgets(2));
  });

  testWidgets('a log over the limit explains itself with the note', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _limitHabit(env, goal: 1, value: 0);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    Finder add() => find.bySemanticsLabel(RegExp(r'\. Add 1$'));
    expect(find.textContaining("That's"), findsNothing);
    // Within the limit: no over-limit toast.
    await tester.tap(add());
    await settle(tester);
    expect(find.textContaining("That's"), findsNothing);
    final HabitEntry within =
        (await env.db.select(env.db.habitEntries).get()).single;
    expect(within.value, 1);

    // The next log is over the limit.
    await tester.tap(add());
    await settle(tester);
    expect(
      find.textContaining("That's 2 glasses today. You wanted at most 1."),
      findsOneWidget,
    );
    expect(
      find.textContaining('"cut my caffeine to 2 cups a day"'),
      findsOneWidget,
    );

    // Each log over the limit says it again.
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    await tester.tap(add());
    await settle(tester);
    expect(
      find.textContaining("That's 3 glasses today. You wanted at most 1."),
      findsOneWidget,
    );

    // Lowering the count never says it.
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'\. Details$')));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Less, today'));
    await settle(tester);
    expect(find.textContaining("That's"), findsNothing);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('a limit habit and its note fit 320 at 200%, $brightness', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);
      await _limitHabit(
        env,
        value: 4,
        note:
            'I sleep better when I stop at two cups, and the afternoon '
            'headache went away too',
      );

      await tester.pumpWidget(
        habitApp(
          env,
          const SingleChildScrollView(child: TodayHabitsSection()),
          brightness: brightness,
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        habitApp(
          env,
          const HabitsPage(),
          brightness: brightness,
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
