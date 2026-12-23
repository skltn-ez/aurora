import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

void main() {
  testWidgets('habits page lists habits with streak, week strip and CTA', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await seededEnv();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Habits'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('Wind down'), findsOneWidget);
    expect(find.text('Start today'), findsWidgets);
    expect(find.text('New habit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('habits page empty state', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    expect(
      find.text('Start with one small thing you want to do most days.'),
      findsOneWidget,
    );
    expect(find.text('New habit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick taps on check and count habits write to the database', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await seededEnv();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    final String readId = await habitIdNamed(env, 'Read');
    final String waterId = await habitIdNamed(env, 'Water');

    await tester.tap(find.bySemanticsLabel('Read, Not yet. Mark'));
    await settle(tester);
    HabitEntry? entry = await env.habits.entryOn(readId, habitTestDay);
    expect(entry?.value, 1);

    // Three quick taps all count: the writes run one after another. The
    // spoken label carries the running count, so each tap uses the next one.
    for (int i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Water, $i / 8 glasses. Add 1'));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await settle(tester);
    entry = await env.habits.entryOn(waterId, habitTestDay);
    expect(entry?.value, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('routine habit opens its sheet and ticks a step', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await seededEnv();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    final String id = await habitIdNamed(env, 'Wind down');

    await tester.tap(find.bySemanticsLabel('Wind down, 0 of 2 done. Open'));
    await tester.pumpAndSettle();
    expect(find.text('Brush teeth'), findsOneWidget);
    expect(find.text('Read a chapter'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Brush teeth'));
    await settle(tester);
    final HabitEntry? entry = await env.habits.entryOn(id, habitTestDay);
    expect(entry?.doneSteps, '0');
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a habit toasts Undo and Undo restores it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await seededEnv();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Read, Not yet. Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);

    expect(find.text('Read deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Read'), findsNothing);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.text('Read'), findsOneWidget);
    expect((await allHabits(env)).any((Habit h) => h.name == 'Read'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new habit form adds a habit and toasts Undo', (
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

    expect(find.text('How you track it'), findsOneWidget);
    expect(find.text('Repeat on'), findsOneWidget);
    expect(find.text('Remind me'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Stretch');
    await tester.pump();
    await tester.tap(find.text('Add habit'));
    await settle(tester);

    expect(find.text('Stretch added'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Stretch'), findsWidgets);
    final List<Habit> all = await allHabits(env);
    expect(all.single.name, 'Stretch');
    expect(all.single.kind, 'check');
    expect(tester.takeException(), isNull);
  });

  testWidgets('ten fast taps on a counter all count', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    // Goal high enough that the habit never fills mid-test.
    await env.habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 100,
      unit: 'glasses',
    );

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    for (int i = 0; i < 10; i++) {
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await settle(tester);

    final String id = await habitIdNamed(env, 'Water');
    final HabitEntry? entry = await env.habits.entryOn(id, habitTestDay);
    expect(entry?.value, 10);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Undo on a saved habit removes it again', (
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
    await tester.enterText(find.byType(TextField).first, 'Stretch');
    await tester.pump();
    await tester.tap(find.text('Add habit'));
    await settle(tester);
    expect(find.text('Stretch added'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settle(tester);

    expect(find.text('Stretch'), findsNothing);
    expect(await allHabits(env), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Undo still works while change tracking is off', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(name: 'Read', kind: 'check');
    await env.settings.setBool(SettingKeys.trackChanges, false);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Read, Not yet. Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);

    expect(find.text('Read deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect((await allHabits(env)).any((Habit h) => h.name == 'Read'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone-counted habit opens its sheet and is never tapped', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Steps',
      kind: 'count',
      goal: 8000,
      unit: 'steps',
      auto: true,
    );

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    // The quick tap opens the sheet; it must not add 500 steps.
    await tester.tap(find.bySemanticsLabel('Steps, 0 / 8,000 steps. Open'));
    await tester.pumpAndSettle();
    expect(find.text('Counted by your phone'), findsOneWidget);
    expect(find.text('0 / 8,000 steps'), findsWidgets);
    expect(find.bySemanticsLabel('More, today'), findsNothing);

    final String id = await habitIdNamed(env, 'Steps');
    expect(await env.habits.entryOn(id, habitTestDay), isNull);

    // Closing the sheet writes nothing either.
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(await env.habits.entryOn(id, habitTestDay), isNull);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('habits page fits at 200% text, 360px, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await seededEnv();
      addTearDown(env.close);

      await tester.pumpWidget(
        habitApp(
          env,
          const HabitsPage(),
          brightness: brightness,
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Habits'), findsOneWidget);
      expect(find.text('New habit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
