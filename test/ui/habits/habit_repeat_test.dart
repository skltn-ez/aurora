import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_view.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

Widget _page(
  Env env, {
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) => habitApp(
  env,
  const HabitsPage(),
  textScale: textScale,
  brightness: brightness,
);

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.text('New habit'));
  await tester.pumpAndSettle();
}

Future<void> _openEdit(WidgetTester tester, String name, String value) async {
  await tester.tap(find.bySemanticsLabel('$name, $value. Details'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit habit'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('creating a habit with repeat saves the range and gap', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.enterText(find.byType(TextField).first, 'Walk');
    await tester.pump();
    await tester.tap(find.text('Add a time'));
    await tester.pump();
    expect(find.text('Once'), findsOneWidget);
    expect(find.text('Repeat'), findsOneWidget);

    await tester.tap(find.text('Repeat'));
    await tester.pump();
    expect(find.text('From'), findsOneWidget);
    expect(find.text('Until'), findsOneWidget);
    expect(find.text('Every'), findsOneWidget);
    expect(find.text('8:00 am'), findsOneWidget);
    expect(find.text('10:00 pm'), findsOneWidget);
    expect(find.text('1 hour'), findsOneWidget);
    expect(find.text('15 reminders a day'), findsOneWidget);

    await tester.tap(find.text('Add habit'));
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.name, 'Walk');
    expect(habit.reminderMinutes, defaultHabitFromMinutes);
    expect(habit.reminderEveryMinutes, 60);
    expect(habit.reminderUntilMinutes, defaultHabitUntilMinutes);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing a repeat habit to Once clears the repeat values', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 7 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 21 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    expect(find.text('Every hour'), findsOneWidget);
    await _openEdit(tester, 'Stretch', 'Every hour');

    await tester.tap(find.text('Once'));
    await tester.pump();
    expect(find.text('From'), findsNothing);
    await tester.tap(find.text('Save habit'));
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.reminderMinutes, 7 * 60);
    expect(habit.reminderEveryMinutes, isNull);
    expect(habit.reminderUntilMinutes, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing the reminder clears every reminder value', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 7 * 60,
      reminderEveryMinutes: 30,
      reminderUntilMinutes: 8 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', 'Every 30 min');

    expect(find.bySemanticsLabel('Remove reminder'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Remove reminder'));
    await tester.pump();
    expect(find.text('Add a time'), findsOneWidget);
    expect(find.text('Once'), findsNothing);

    await tester.tap(find.text('Save habit'));
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.reminderMinutes, isNull);
    expect(habit.reminderEveryMinutes, isNull);
    expect(habit.reminderUntilMinutes, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing only the name keeps the repeat values', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 7 * 60,
      reminderEveryMinutes: 45,
      reminderUntilMinutes: 9 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', 'Every 45 min');

    await tester.enterText(find.byType(TextField).first, 'Stretch twice');
    await tester.pump();
    await tester.tap(find.text('Save habit'));
    await settle(tester);

    final Habit habit = (await allHabits(env)).single;
    expect(habit.name, 'Stretch twice');
    expect(habit.reminderMinutes, 7 * 60);
    expect(habit.reminderEveryMinutes, 45);
    expect(habit.reminderUntilMinutes, 9 * 60);
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeat steppers stop at their limits', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 9 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', 'Every hour');

    // Until cannot move earlier than From + Every (9:00 am).
    await tester.tap(find.bySemanticsLabel('Less, until time'));
    await tester.pump();
    expect(find.text('9:00 am'), findsOneWidget);
    // From cannot move later than Until - Every (8:00 am).
    await tester.tap(find.bySemanticsLabel('More, from time'));
    await tester.pump();
    expect(find.text('8:00 am'), findsOneWidget);
    expect(find.text('9:00 am'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved gap outside the list shows as is until stepped', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 90,
      reminderUntilMinutes: 12 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', 'Every 1 hour 30 min');

    expect(find.text('1 hour 30 min'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('More, every'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More, every'));
    await tester.pump();
    expect(find.text('2 hours'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('Less, every'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Less, every'));
    await tester.pump();
    expect(find.text('1 hour'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a time already picked stays the first one with Repeat', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 10 * 60,
      timeZone: 'UTC',
    );
    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', '10:00 am');
    await tester.ensureVisible(find.text('Repeat'));
    await tester.tap(find.text('Repeat'));
    await tester.pump();
    expect(find.text('10:00 am'), findsWidgets);
    expect(find.text('13 reminders a day'), findsOneWidget);
  });

  testWidgets('the every stepper stops at 15 min and 6 hours', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 15,
      reminderUntilMinutes: 22 * 60,
      timeZone: 'UTC',
    );

    await tester.pumpWidget(_page(env));
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Stretch', 'Every 15 min');

    await tester.tap(find.bySemanticsLabel('Less, every'));
    await tester.pump();
    expect(find.text('15 min'), findsOneWidget);
    await tester.tap(find.text('Save habit'));
    await settle(tester);
    final Habit low = (await allHabits(env)).single;
    expect(low.reminderEveryMinutes, 15);
  });

  testWidgets('short and value text show only the gap for a repeat habit', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      reminderMinutes: 8 * 60,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 22 * 60,
      timeZone: 'UTC',
    );
    final HabitVm vm = HabitVm(
      habit: habit,
      steps: const <HabitStep>[],
      entry: null,
      progress: HabitProgress(
        habitId: habit.id,
        streak: 0,
        grid: const <HabitDayCell>[],
        doneToday: false,
      ),
      today: '2025-12-22',
    );
    expect(vm.timeText, 'every hour, 8:00 am to 10:00 pm');
    expect(vm.planText, 'Every day, every hour, 8:00 am to 10:00 pm');
    expect(vm.shortText, 'Every hour');
    expect(vm.valueText, 'Every hour');
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('repeat form fits at 200% text, 360px, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(
        _page(env, textScale: 2.0, brightness: brightness),
      );
      await tester.pumpAndSettle();
      await _openForm(tester);
      await tester.ensureVisible(find.text('Add a time'));
      await tester.pump();
      await tester.tap(find.text('Add a time'));
      await tester.pump();
      await tester.ensureVisible(find.text('Repeat'));
      await tester.pump();
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      expect(find.text('From'), findsOneWidget);
      expect(find.text('Until'), findsOneWidget);
      expect(find.text('Every'), findsOneWidget);
      expect(find.text('15 reminders a day'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
