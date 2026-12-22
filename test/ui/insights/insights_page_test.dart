import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home, {Brightness brightness = Brightness.light}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

/// The page is a lazy ListView; drag it like the gallery test does.
Future<void> _scrollThrough(WidgetTester tester) async {
  final Finder list = find.byType(ListView);
  expect(list, findsOneWidget);
  for (int step = 0; step < 8; step++) {
    await tester.drag(list, const Offset(0, -700));
    await tester.pump();
  }
  for (int step = 0; step < 8; step++) {
    await tester.drag(list, const Offset(0, 700));
    await tester.pump();
  }
}

/// One finished task (Thu), one meal (Sat, 500 kcal), one expense (Sun,
/// Rs 450) and one open suggestion, all inside the week ending 2025-12-22.
Future<Env> _seeded() async {
  final Env env = Env();
  final Task task = await env.tasks.createTask(
    title: 'Pay rent',
    day: '2025-12-18',
  );
  await env.tasks.setDone(task.id, '2025-12-18', true);
  await env.food.createMeal(
    day: '2025-12-20',
    items: const <MealItemDraft>[MealItemDraft(name: 'Rice bowl', kcal: 500)],
  );
  await env.money.addTransaction(
    day: '2025-12-21',
    kind: 'expense',
    amountMinor: 45000,
    categoryId: 'out',
    note: 'Lunch',
  );
  await env.suggestions.create(
    kind: 'task',
    title: 'Do the hard tasks before noon',
    body: 'You finished most tasks in the morning last week.',
  );
  return env;
}

void main() {
  testWidgets('insights shows the week sentence and metric charts', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Last week, 16 to 22 December'), findsOneWidget);
    // Tasks is the default metric; Thursday is its biggest day.
    expect(find.text('Thursday: 1 task done'), findsOneWidget);
    expect(find.text('1 done across the week'), findsOneWidget);

    await tester.tap(find.text('Calories'));
    await tester.pumpAndSettle();
    expect(find.text('Saturday: 1,600 kcal under'), findsOneWidget);
    expect(find.text('Dashed line is your 2,100 goal'), findsOneWidget);

    await tester.tap(find.text('Money'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday: Rs 450 spent'), findsOneWidget);
    expect(find.text('Rs 450 spent across the week'), findsOneWidget);

    await tester.tap(find.text('Habits'));
    await tester.pumpAndSettle();
    expect(
      find.text('No habits yet. Add one and this fills in.'),
      findsOneWidget,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('insights empty state says so instead of a flat chart', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('No finished tasks yet this week.'), findsOneWidget);
    expect(find.textContaining('done across the week'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('suggestion Yes runs onAccept; No decides through the '
      'repository', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.suggestions.create(
      kind: 'food',
      title: 'Plan lighter weekend meals',
      body: 'Saturday ran well over your goal.',
    );
    Suggestion? accepted;

    await tester.pumpWidget(
      _app(env, InsightsPage(onAccept: (Suggestion s) => accepted = s)),
    );
    await tester.pumpAndSettle();

    expect(find.text("What I'd change"), findsOneWidget);
    expect(find.text('Plan lighter weekend meals'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);

    // The card sits below the fold at 2x text; scroll its Yes button on screen.
    await tester.ensureVisible(find.text('Yes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pump();
    expect(accepted?.title, 'Plan lighter weekend meals');
    // Yes itself writes nothing: the card stays open for onAccept to act on.
    expect(find.text('Plan lighter weekend meals'), findsOneWidget);

    await tester.ensureVisible(find.text('No'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Plan lighter weekend meals'), findsNothing);

    // Drift streams never finish under the fake clock, so read the rows
    // directly instead of awaiting watchOpen().first.
    final List<Suggestion> rows = await env.db.select(env.db.suggestions).get();
    expect(rows.single.state, 'dismissed');
    expect(tester.takeException(), isNull);
  });

  testWidgets('suggestion without onAccept offers only No', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.suggestions.create(
      kind: 'task',
      title: 'Do the hard tasks before noon',
    );

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('No'));
    await tester.pumpAndSettle();
    // Yes would do nothing real, so it is not offered.
    expect(find.text('Yes'), findsNothing);
    expect(find.text('No'), findsOneWidget);

    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Do the hard tasks before noon'), findsNothing);
    final List<Suggestion> rows = await env.db.select(env.db.suggestions).get();
    expect(rows.single.state, 'dismissed');
    expect(tester.takeException(), isNull);
  });

  testWidgets('chart exposes a whole-week text equivalent', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Tasks done each day this week: '
        'Tue 0, Wed 0, Thu 1, Fri 0, Sat 0, Sun 0, Mon 0',
      ),
      findsOneWidget,
    );
    handle.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('habit week ignores days before the habit existed', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Friday 2025-12-19: the habit is created today, so the six earlier days
    // of the week were never planned for it.
    final Env env = Env(now: DateTime.utc(2025, 12, 19, 9));
    addTearDown(env.close);
    final Habit habit = await env.habits.createHabit(
      name: 'Stretch',
      kind: 'check',
    );
    await env.habits.setEntry(habitId: habit.id, day: '2025-12-19', value: 1);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Habits'));
    await tester.pumpAndSettle();

    expect(find.text('Friday: 1 of 1 habit'), findsOneWidget);
    expect(find.text('1 of 1 done across the week'), findsOneWidget);

    // A day with nothing planned says so instead of "0 of 0 habits".
    await tester.ensureVisible(find.text('Mon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(find.text('Monday: nothing planned'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calorie sentence is honest on days with nothing logged', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // _seeded logs food only on Saturday: one day of data, six empty days.
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Calories'));
    await tester.pumpAndSettle();
    expect(find.text('Saturday: 1,600 kcal under'), findsOneWidget);

    await tester.ensureVisible(find.text('Mon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(find.text('Monday: nothing logged'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tie between days picks the earliest one', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final Task monday = await env.tasks.createTask(
      title: 'Water plants',
      day: '2025-12-16',
    );
    await env.tasks.setDone(monday.id, '2025-12-16', true);
    final Task wednesday = await env.tasks.createTask(
      title: 'Call bank',
      day: '2025-12-18',
    );
    await env.tasks.setDone(wednesday.id, '2025-12-18', true);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();

    // Tuesday 2025-12-16 and Thursday 2025-12-18 tie at one task; the
    // earlier day, Tuesday, is the one shown.
    expect(find.text('Tuesday: 1 task done'), findsOneWidget);
    expect(find.text('2 done across the week'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('insights follows midnight while the app stays open', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const InsightsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Last week, 16 to 22 December'), findsOneWidget);

    // 09:00 -> next day 01:00 crosses the local midnight the ticker waits for.
    env.clock.advance(const Duration(hours: 16));
    await tester.pump(const Duration(hours: 16));
    await tester.pumpAndSettle();

    expect(find.text('Last week, 17 to 23 December'), findsOneWidget);
    expect(find.text('Last week, 16 to 22 December'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('insights fits at 360px 2x text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _seeded();
      addTearDown(env.close);

      await tester.pumpWidget(
        _app(env, const InsightsPage(), brightness: brightness),
      );
      await tester.pumpAndSettle();
      expect(find.text('Insights'), findsOneWidget);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
