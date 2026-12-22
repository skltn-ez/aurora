import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/insights/analytics_pane.dart';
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

/// The page is a lazy ListView, so below-the-fold cards are not built until
/// scrolled to.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Drag the whole page so every card builds, like the money test does.
Future<void> _scrollThrough(WidgetTester tester) async {
  final Finder list = find.byType(Scrollable).first;
  expect(list, findsOneWidget);
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, -700));
    await tester.pump();
  }
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, 700));
    await tester.pump();
  }
}

/// A task, a habit and an expense, all changed today by the user.
Future<Env> _seeded() async {
  final Env env = Env();
  await env.tasks.createTask(title: 'Water plants', day: '2025-12-22');
  await env.habits.createHabit(name: 'Stretch', kind: 'check');
  await env.money.addTransaction(
    day: '2025-12-22',
    kind: 'expense',
    amountMinor: 12000,
    categoryId: 'out',
    note: 'Tea',
  );
  return env;
}

void main() {
  testWidgets('analytics empty state', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    expect(find.text('Analytics'), findsOneWidget);
    await _scrollTo(tester, find.text('0 changes in 7 days'));
    expect(find.text('New changes will show up here'), findsOneWidget);
    await _scrollTo(tester, find.text('Nothing written down yet.'));
    await _scrollTo(tester, find.text('Track changes'));
    expect(find.text('Clear'), findsNothing);
    expect(find.text('Undo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('analytics shows totals, kinds, history and per-row Undo', (
    WidgetTester tester,
  ) async {
    // Tall enough that every history row is built at once, so the Undo count
    // covers all of them (the page is lazy and builds only what is on screen).
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('3 changes in 7 days'));
    expect(find.text('0 made by Aurora, 3 by you'), findsOneWidget);
    await _scrollTo(tester, find.text('What changed'));
    await _scrollTo(tester, find.text('History'));
    await _scrollTo(tester, find.textContaining('Eating out'));

    // Every eligible row has an Undo pill.
    expect(find.text('Undo'), findsNWidgets(3));
    expect(find.textContaining('Water plants'), findsWidgets);
    expect(find.textContaining('Stretch'), findsWidgets);

    await tester.tap(find.text('Undo').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('Undone'), findsOneWidget);
    // The undone row and the undo row itself hide Undo; two remain.
    expect(find.text('Undo'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Undo refused after a later change shows a clear message', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final Task task = await env.tasks.createTask(
      title: 'Call bank',
      day: '2025-12-22',
    );
    await env.tasks.updateTask(task.copyWith(title: 'Call bank again'));

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Added Call bank'));
    // Newest first: "Renamed a task…" then "Added Call bank". Undo the older
    // create row — it is the second Undo button.
    await tester.tap(find.text('Undo').last);
    await tester.pumpAndSettle();

    expect(find.textContaining("Can't undo"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kind filter narrows the history', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('History'));
    await tester.tap(find.widgetWithText(AuroraPressable, 'Tasks').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('Water plants'), findsWidgets);
    expect(find.textContaining('Eating out'), findsNothing);
    expect(find.textContaining('Stretch'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clear history asks first, then empties the log', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Clear history'));
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Clear history?'), findsOneWidget);

    await tester.tap(find.widgetWithText(AuroraPillButton, 'Clear history'));
    await tester.pumpAndSettle();

    expect(find.textContaining('History cleared'), findsOneWidget);
    await _scrollTo(tester, find.text('Nothing written down yet.'));
    expect(find.text('Clear'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracking switch turns tracking off and says so', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Track changes'));
    await tester.tap(find.byType(AuroraSwitch));
    await tester.pumpAndSettle();

    expect(await env.settings.getBool(SettingKeys.trackChanges), isFalse);
    await _scrollTo(
      tester,
      find.text('Tracking is off, so new changes are not written down.'),
    );
    expect(
      find.text('Tracking is off, so new changes are not written down.'),
      findsOneWidget,
    );

    // With tracking off, new writes stay out of the visible history.
    await env.tasks.createTask(title: 'Hidden change', day: '2025-12-22');
    await tester.pumpAndSettle();
    expect(find.textContaining('Hidden change'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('analytics builds only the visible history rows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.db.batch((b) {
      b.insertAll(env.db.changeLogs, <ChangeLog>[
        for (var i = 0; i < 2000; i++)
          ChangeLog(
            id: 'row$i',
            seq: i + 1,
            atUtc: '2025-12-22T09:00:00.000Z',
            day: '2025-12-22',
            zone: 'UTC',
            who: 'user',
            kind: 'task',
            summary: 'Change $i',
            visible: true,
            undone: false,
          ),
      ]);
    });

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('History'));
    await tester.scrollUntilVisible(
      find.text('Change 1999'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // Newest first: the top row is built, the oldest is far below the fold
    // and must not exist in the tree yet.
    expect(find.text('Change 1999'), findsOneWidget);
    expect(find.text('Change 0'), findsNothing);
    expect(find.text('Undo'), findsWidgets);

    // Scroll to the bottom; the far rows build only as they appear.
    final Finder scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 300 && find.text('Change 0').evaluate().isEmpty; i++) {
      await tester.drag(scrollable, const Offset(0, -3000));
      await tester.pump();
    }
    expect(find.text('Change 0'), findsOneWidget);
    // Rows scrolled past are disposed again: still not all 2,000 exist.
    expect(find.text('Change 1999'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('analytics follows midnight while the app stays open', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.tasks.createTask(title: 'Seed', day: '2025-12-22');

    await tester.pumpWidget(_app(env, AnalyticsPane(onBack: () {})));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Today'));
    expect(find.text('Today'), findsWidgets);

    // 09:00 -> next day 01:00 crosses the local midnight the ticker waits for.
    env.clock.advance(const Duration(hours: 16));
    await tester.pump(const Duration(hours: 16));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Yesterday'));
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('analytics fits at 360px 2x text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _seeded();
      addTearDown(env.close);

      await tester.pumpWidget(
        _app(env, AnalyticsPane(onBack: () {}), brightness: brightness),
      );
      await tester.pumpAndSettle();
      expect(find.text('Analytics'), findsOneWidget);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
