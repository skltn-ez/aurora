import 'package:aurora/app_providers.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final DateTime _now = DateTime.utc(2025, 12, 22, 9);

Future<Env> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: _now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        calendarNamesProvider.overrideWith(
          (Ref ref) => Stream<Map<String, String>>.value(const {
            'google': 'Google Calendar',
          }),
        ),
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
  testWidgets('empty agenda shows the connect prompt and back button', (
    WidgetTester tester,
  ) async {
    var back = 0;
    var connect = 0;
    await _pump(
      tester,
      AgendaPage(onBack: () => back++, onOpenCalendars: () => connect++),
    );

    expect(find.text("What's next"), findsOneWidget);
    expect(
      find.text(
        'Nothing with a time yet. Connect a calendar, or tell me something '
        'like "dentist tomorrow at 10".',
      ),
      findsOneWidget,
    );
    expect(find.text('No calendar connected'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Back to Today'));
    await tester.tap(find.text('Connect'));
    expect(back, 1);
    expect(connect, 1);
  });

  testWidgets(
    'groups by day, shows a task of today without a time as Any time',
    (WidgetTester tester) async {
      final Env env = await _pump(tester, AgendaPage(onSyncNow: () {}));
      await env.tasks.createTask(
        title: 'Call mum',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      await env.tasks.createTask(
        title: 'Water plants',
        day: '2025-12-22',
        who: 'user',
      );
      await env.tasks.createTask(
        title: 'Early bird',
        day: '2025-12-22',
        timeMinutes: 7 * 60,
        who: 'user',
      );
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-23',
        startMinutes: 9 * 60,
        endMinutes: 9 * 60 + 30,
        source: 'google',
        who: 'user',
      );
      await env.calendar.upsertEvent(
        title: 'Holiday',
        day: '2025-12-24',
        allDay: true,
        source: 'google',
        who: 'user',
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Early bird'), findsOneWidget);
      expect(find.text('Call mum'), findsOneWidget);
      expect(find.text('Dentist'), findsOneWidget);
      // All-day events stay off the list.
      expect(find.text('Water plants'), findsOneWidget);
      expect(find.text('Any time'), findsOneWidget);
      expect(find.text('Holiday'), findsNothing);
      expect(find.text('7:00 am'), findsOneWidget);
      expect(find.text('10:00 am'), findsOneWidget);
      expect(find.text('9:00 am'), findsOneWidget);
      expect(find.text('Until 9:30 am, Google Calendar'), findsOneWidget);
      // A connected source flips the bottom bar to the sync state.
      expect(find.text('Events up to date'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
    },
  );

  testWidgets('groups overdue one-offs and repeating tasks by day', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, AgendaPage(onSyncNow: () {}));
    await env.tasks.createTask(
      title: 'Pay rent',
      day: '2025-12-21',
      timeMinutes: 9 * 60,
      who: 'user',
    );
    await env.tasks.createTask(
      title: 'Stretch',
      day: '2025-12-22',
      timeMinutes: 7 * 60,
      repeat: 'day',
      who: 'user',
    );
    await tester.pumpAndSettle();

    // The overdue timed one-off gets its own past-day heading.
    expect(find.text('Sunday 21 December'), findsOneWidget);
    expect(find.text('Pay rent'), findsOneWidget);
    // The daily repeat lands on today and each coming day.
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Stretch'), findsWidgets);
  });
}
