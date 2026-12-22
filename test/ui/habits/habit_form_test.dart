import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

void main() {
  testWidgets('the habit form closes after saving each kind', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();

    Future<void> saveOne(String name, String? kind, List<String> steps) async {
      await tester.tap(find.text('New habit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, name);
      await tester.pump();
      if (kind != null) {
        await tester.tap(find.text(kind));
        await tester.pump();
      }
      for (int i = 0; i < steps.length; i++) {
        await tester.enterText(find.byType(TextField).at(i + 1), steps[i]);
      }
      await tester.pump();
      await tester.tap(find.text('Add habit'));
      await settle(tester);
      expect(find.text('How you track it'), findsNothing);
      expect(find.text('$name added'), findsOneWidget);
      // The toast floats over the "New habit" button; let it leave first.
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
    }

    await saveOne('Stretch', null, const <String>[]);
    await saveOne('Water', 'Count', const <String>[]);
    await saveOne('Wind down', 'Routine', const <String>[
      'Brush teeth',
      'Read a chapter',
    ]);

    final List<Habit> all = await allHabits(env);
    expect(all.map((Habit h) => h.name), ['Stretch', 'Water', 'Wind down']);
    expect(all.map((Habit h) => h.kind), ['check', 'count', 'steps']);
    final String windDown = all.last.id;
    final List<HabitStep> steps = await (env.db.select(
      env.db.habitSteps,
    )..where((HabitSteps s) => s.habitId.equals(windDown))).get();
    expect(steps.map((HabitStep s) => s.body), [
      'Brush teeth',
      'Read a chapter',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the habit form without saving writes nothing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    final int logged = (await env.db.select(env.db.changeLogs).get()).length;

    await tester.tap(find.text('New habit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Scratch');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    expect(find.text('How you track it'), findsNothing);
    expect(await allHabits(env), isEmpty);
    expect((await env.db.select(env.db.changeLogs).get()).length, logged);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the habit sheet without changes writes nothing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Wind down',
      kind: 'steps',
      steps: const <String>['Brush teeth'],
    );

    await tester.pumpWidget(habitApp(env, const HabitsPage()));
    await tester.pumpAndSettle();
    final int logged = (await env.db.select(env.db.changeLogs).get()).length;

    await tester.tap(find.bySemanticsLabel('Wind down, 0 of 1 done. Open'));
    await tester.pumpAndSettle();
    expect(find.text('Brush teeth'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    expect(find.text('Brush teeth'), findsNothing);
    expect(await env.db.select(env.db.habitEntries).get(), isEmpty);
    expect((await env.db.select(env.db.changeLogs).get()).length, logged);
    expect(tester.takeException(), isNull);
  });
}
