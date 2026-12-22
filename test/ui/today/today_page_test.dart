import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// Monday 2025-12-22, 09:00 UTC.
final DateTime _now = DateTime.utc(2025, 12, 22, 9);

Future<Env> _pump(WidgetTester tester, Widget home, {DateTime? now}) async {
  // A tall surface keeps every lazy ListView child built.
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now ?? _now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  return env;
}

void main() {
  testWidgets('empty Today shows greeting, empty cards and prompts', (
    WidgetTester tester,
  ) async {
    var opened = 0;
    await _pump(
      tester,
      TodayPage(
        onOpenAgenda: () => opened++,
        onOpenCalendars: () {},
        onOpenFood: () {},
        onOpenMoney: () {},
        onOpenTalk: () {},
      ),
    );

    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('Monday 22 December, 0 to do'), findsOneWidget);
    expect(find.text("What's next"), findsOneWidget);
    expect(find.text('Nothing with a time is coming up.'), findsOneWidget);
    expect(find.text('Connect a calendar'), findsOneWidget);
    expect(
      find.text(
        'Nothing here yet. Say something like "remind me to call mum at 6" and it lands on this list.',
      ),
      findsOneWidget,
    );
    expect(find.text('Add something'), findsOneWidget);
    expect(find.text('2,100 kcal left'), findsOneWidget);
    // Seeded expense categories total Rs 35,000 of monthly budget.
    expect(find.text('Rs 35,000 left'), findsOneWidget);
    expect(find.text('Rs 0 spent'), findsOneWidget);
    // The habits slot is null, so nothing is drawn for it.
    expect(find.text('Habits'), findsNothing);
    expect(find.text('Coming up'), findsNothing);
  });

  testWidgets('lists today and coming up, merges events into what\'s next', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(
      tester,
      const TodayPage(onOpenCalendars: _noop),
    );
    await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      timeMinutes: 18 * 60,
      who: 'user',
    );
    await env.tasks.createTask(
      title: 'Buy milk',
      day: '2025-12-22',
      who: 'user',
    );
    await env.tasks.createTask(
      title: 'Water plants',
      day: '2025-12-23',
      timeMinutes: 8 * 60,
      repeat: 'day',
      who: 'user',
    );
    await env.calendar.upsertEvent(
      title: 'Dentist',
      day: '2025-12-22',
      startMinutes: 19 * 60,
      endMinutes: 19 * 60 + 45,
      source: 'google',
      who: 'user',
    );
    await tester.pumpAndSettle();

    // "What's next" picks the earliest timed item, then the same-day next.
    expect(find.text('Call mum'), findsWidgets);
    expect(find.text('In 9 hours'), findsOneWidget);
    expect(find.text('6:00 pm, task'), findsOneWidget);
    expect(find.text('Then Dentist at 7:00 pm'), findsOneWidget);

    // Today card holds today's tasks; Coming up shows later days with labels.
    expect(find.text('Buy milk'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
    expect(find.text('Tomorrow, 8:00 am'), findsOneWidget);
    expect(find.text('Events up to date'), findsNothing);
  });

  testWidgets('overdue one-offs lead Today, show their day and count', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const TodayPage());
    await env.tasks.createTask(
      title: 'Pay rent',
      day: '2025-12-21',
      who: 'user',
    );
    await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      who: 'user',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('2 to do'), findsOneWidget);
    expect(find.text('Pay rent'), findsOneWidget);
    expect(find.text('21 December'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Pay rent')).dy,
      lessThan(tester.getTopLeft(find.text('Call mum')).dy),
    );
  });

  testWidgets('hides "What\'s next" when the setting is off', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const TodayPage());
    await env.settings.setBool(SettingKeys.showWhatsNext, false);
    await tester.pumpAndSettle();
    expect(find.text("What's next"), findsNothing);
  });

  testWidgets('ticking a repeating task marks only that day', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, const TodayPage());
    final Task task = await env.tasks.createTask(
      title: 'Stretch',
      day: '2025-12-22',
      timeMinutes: 7 * 60,
      repeat: 'day',
      who: 'user',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Mark as done: Stretch'));
    await tester.pumpAndSettle();

    final List<TaskOccurrence> today = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    );
    final List<TaskOccurrence> tomorrow = await env.tasks.occurrencesBetween(
      '2025-12-23',
      '2025-12-23',
    );
    expect(today.singleWhere((o) => o.task.id == task.id).done, isTrue);
    expect(tomorrow.singleWhere((o) => o.task.id == task.id).done, isFalse);
    handle.dispose();
  });

  testWidgets('suggestion banner dismisses; row-less actions go to onAccept', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    Suggestion? accepted;
    final Env env = await _pump(
      tester,
      TodayPage(onAccept: (Suggestion s) => accepted = s),
    );
    await env.suggestions.create(
      kind: 'task',
      title: 'Move gym to 6 pm',
      body: 'You keep pushing it.',
      who: 'aurora',
    );
    await tester.pumpAndSettle();

    expect(find.text('Move gym to 6 pm'), findsOneWidget);
    expect(find.text('You keep pushing it.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Dismiss suggestion'));
    await tester.pumpAndSettle();
    expect(find.text('Move gym to 6 pm'), findsNothing);

    // No plan rows and no engine: the page hands the tap to onAccept and
    // leaves the suggestion open for it to decide.
    await env.suggestions.create(
      kind: 'task',
      title: 'Plan Monday',
      who: 'aurora',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(accepted?.title, 'Plan Monday');
    final List<Suggestion> all = await (env.db.select(
      env.db.suggestions,
    )..where((s) => s.title.equals('Plan Monday'))).get();
    expect(all.single.state, 'open');
    handle.dispose();
  });

  testWidgets('row-less suggestion hides its action without onAccept', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, const TodayPage());
    await env.suggestions.create(
      kind: 'task',
      title: 'Plan Monday',
      who: 'aurora',
    );
    await tester.pumpAndSettle();

    expect(find.text('Plan Monday'), findsOneWidget);
    expect(find.bySemanticsLabel('View'), findsNothing);
    expect(find.bySemanticsLabel('Dismiss suggestion'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Today follows the clock when the app returns to foreground', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const TodayPage());
    await env.tasks.createTask(
      title: 'Morning run',
      day: '2025-12-23',
      timeMinutes: 7 * 60,
      who: 'user',
    );
    await tester.pumpAndSettle();

    expect(find.text('Coming up'), findsOneWidget);
    expect(find.text('Morning run'), findsNWidgets(2));

    env.clock.advance(const Duration(days: 1));
    // The order Android sends them in.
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

    expect(find.textContaining('1 to do'), findsOneWidget);
    expect(find.text('Coming up'), findsNothing);
    // In the task list, and still under What's next: 7:00 has passed, but the
    // task is not done.
    expect(find.text('Morning run'), findsNWidgets(2));
  });

  testWidgets('Today follows the clock across midnight', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const TodayPage());
    await env.tasks.createTask(
      title: 'Morning run',
      day: '2025-12-23',
      who: 'user',
    );
    await tester.pumpAndSettle();
    expect(find.text('Coming up'), findsOneWidget);

    // The midnight timer fires on the fake clock; the app clock has moved
    // on to the next day, so the lists rebuild around the new today.
    env.clock.advance(const Duration(days: 1));
    await tester.pump(const Duration(hours: 16));
    await tester.pumpAndSettle();

    expect(find.textContaining('1 to do'), findsOneWidget);
    expect(find.text('Coming up'), findsNothing);
  });

  testWidgets('habitsSection draws inside the Habits card', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const TodayPage(habitsSection: Text('Habit block')));
    expect(find.text('Habits'), findsOneWidget);
    expect(find.text('Habit block'), findsOneWidget);
    // "See all" links on both the What's next and Habits cards.
    expect(find.text('See all'), findsNWidgets(2));
  });

  testWidgets('callbacks fire from header and cards', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    var agenda = 0;
    var settings = 0;
    var food = 0;
    var money = 0;
    await _pump(
      tester,
      TodayPage(
        onOpenAgenda: () => agenda++,
        onOpenSettings: () => settings++,
        onOpenFood: () => food++,
        onOpenMoney: () => money++,
      ),
    );

    await tester.tap(find.bySemanticsLabel('See everything coming up'));
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.tap(find.bySemanticsLabel('Food today'));
    await tester.tap(find.bySemanticsLabel('Money this month'));
    await tester.pumpAndSettle();

    expect(agenda, 1);
    expect(settings, 1);
    expect(food, 1);
    expect(money, 1);
    handle.dispose();
  });
}

void _noop() {}
