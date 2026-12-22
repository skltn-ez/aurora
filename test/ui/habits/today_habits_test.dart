import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const String _today = '2025-12-22'; // a Monday

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) {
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
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: Scaffold(body: SingleChildScrollView(child: home)),
    ),
  );
}

Future<Env> _seeded() async {
  final Env env = Env();
  await env.habits.createHabit(name: 'Read', kind: 'check');
  await env.habits.createHabit(
    name: 'Water',
    kind: 'count',
    goal: 8,
    unit: 'glasses',
  );
  return env;
}

/// A plain query, not a drift stream: awaiting `watchX().first` inside
/// testWidgets never finishes under the fake clock.
Future<String> _habitId(Env env, String name) async {
  final List<Habit> all = await env.db.select(env.db.habits).get();
  return all.firstWhere((Habit h) => h.name == name).id;
}

/// Bounded settle: enough frames for writes, streams and animations, without
/// waiting forever if something keeps scheduling frames.
Future<void> _settle(WidgetTester tester, [int frames = 40]) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('stack view shows the top card and dots, dot switches cards', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();

    // Only the top card is exposed to semantics; the one behind is hidden.
    final Finder readDetails = find.bySemanticsLabel('Read, Not yet. Details');
    final Finder waterDetails = find.bySemanticsLabel(
      'Water, 0 / 8 glasses. Details',
    );
    expect(
      readDetails.evaluate().isNotEmpty != waterDetails.evaluate().isNotEmpty,
      isTrue,
      reason: 'exactly one card is on top',
    );
    expect(find.bySemanticsLabel('Show Read'), findsOneWidget);
    expect(find.bySemanticsLabel('Show Water'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Show Water'));
    await tester.pumpAndSettle();

    expect(waterDetails, findsOneWidget);
    expect(readDetails, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick tap on the deck card writes to the database', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(name: 'Read', kind: 'check');

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();

    final String id = await _habitId(env, 'Read');
    await tester.tap(find.bySemanticsLabel('Read, Not yet. Mark'));
    await _settle(tester);

    final HabitEntry? entry = await env.habits.entryOn(id, _today);
    expect(entry?.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card body opens the habit sheet', (WidgetTester tester) async {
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

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Wind down, 0 of 1 done. Details'));
    await tester.pumpAndSettle();
    expect(find.text('Brush teeth'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('row view shows tiles and taps write to the database', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString(SettingKeys.habitView, 'row');
    await env.habits.createHabit(name: 'Read', kind: 'check');
    await env.habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
    );

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();

    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Water'), findsOneWidget);
    expect(find.bySemanticsLabel('Show Read'), findsNothing);

    final String id = await _habitId(env, 'Read');
    await tester.tap(find.bySemanticsLabel('Read, Not yet. Mark'));
    await _settle(tester);
    final HabitEntry? entry = await env.habits.entryOn(id, _today);
    expect(entry?.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('habit planned on another day shows the empty line', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    // Tuesday only; the fixed clock is a Monday.
    await env.habits.createHabit(
      name: 'Call mum',
      kind: 'check',
      weekdays: const <int>{1},
    );

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();

    expect(
      find.text('No habits today. Try saying "read 10 pages every night".'),
      findsOneWidget,
    );
    expect(find.text('Call mum'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('today habits follow the clock across midnight', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    // Tuesday only; the fixed clock is a Monday.
    await env.habits.createHabit(
      name: 'Call mum',
      kind: 'check',
      weekdays: const <int>{1},
    );

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();
    expect(find.text('Call mum'), findsNothing);

    // The midnight timer fires on the fake clock; the app clock has moved
    // on to Tuesday, so the habit planned for it shows up.
    env.clock.advance(const Duration(days: 1));
    await tester.pump(const Duration(hours: 16));
    await tester.pumpAndSettle();

    expect(find.text('Call mum'), findsWidgets);
    expect(
      find.text('No habits today. Try saying "read 10 pages every night".'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('today habits refresh when the app returns to the foreground', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.habits.createHabit(
      name: 'Call mum',
      kind: 'check',
      weekdays: const <int>{1},
    );

    await tester.pumpWidget(_app(env, const TodayHabitsContent()));
    await tester.pumpAndSettle();
    expect(find.text('Call mum'), findsNothing);

    // The day changed while the app was away; coming back re-reads today.
    env.clock.advance(const Duration(days: 1));
    for (final AppLifecycleState state in const <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(find.text('Call mum'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('section card has the title and See all action', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);
    var opened = 0;

    await tester.pumpWidget(
      _app(env, TodayHabitsSection(onOpenAll: () => opened++)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Habits'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('See all habits'));
    await tester.pump();
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('today habits fits at 200% text, 360px, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _seeded();
      addTearDown(env.close);

      await tester.pumpWidget(
        _app(
          env,
          const TodayHabitsSection(),
          brightness: brightness,
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Habits'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
