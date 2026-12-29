import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:aurora/ui/today/event_details.dart';
import 'package:aurora/ui/today/event_sheet.dart';
import 'package:aurora/ui/today/today_format.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

// The event sheet's Place, Details and Notes parts.

const String _notes =
    'Bring your laptop.\nJoin at https://meet.example.com/abc.';

Future<CalendarEvent> _add(Env env, String day, {String? location}) =>
    env.calendar.upsertEvent(
      title: 'Workshop',
      day: day,
      startMinutes: 7 * 60,
      endMinutes: 9 * 60 + 30,
      source: '3',
      externalId: 'i|3|7|$day',
      location: Value<String?>(location),
    );

Future<void> _open(
  WidgetTester tester,
  Env env,
  String id, {
  ThemeData? theme,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(411, 890);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        calendarNamesProvider.overrideWith(
          (ref) => Stream<Map<String, String>>.value(const <String, String>{
            '3': 'Study',
          }),
        ),
        eventDetailsProvider.overrideWith(
          (ref, key) async =>
              const EventDetails(notes: _notes, repeats: 'Repeats every week'),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showEventSheet(context, id),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

void main() {
  final DateTime now = DateTime.utc(2025, 12, 22, 9);

  testWidgets('shows the place, details and notes of an event', (tester) async {
    final Env env = Env(now: now);
    final CalendarEvent event = await _add(
      env,
      '2025-12-25',
      location: 'Room 4, Main block',
    );
    await _open(tester, env, event.id);

    expect(find.text('Room 4, Main block'), findsOneWidget);
    expect(find.text('Open in Maps'), findsOneWidget);
    expect(find.text('Thursday 25 December, 2 h 30 min'), findsOneWidget);
    expect(find.text('Repeats every week'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text(_notes), findsOneWidget);
    expect(find.text('Open meet.example.com'), findsOneWidget);
    // One event with this name: nothing to choose.
    expect(find.text('All with this name'), findsNothing);

    // Closing without a change saves nothing of the user's.
    await _done(tester);
    expect((await env.calendar.byId(event.id))!.ownLocation, isNull);
  });

  testWidgets('a typed place is saved for this event', (tester) async {
    final Env env = Env(now: now);
    final CalendarEvent event = await _add(env, '2025-12-25');
    final CalendarEvent other = await _add(env, '2026-01-01');
    await _open(tester, env, event.id);
    expect(find.text('Open in Maps'), findsNothing);

    await tester.enterText(find.byType(TextField), ' Lab 2 ');
    await tester.pump();
    expect(find.text('Open in Maps'), findsOneWidget);
    await _done(tester);
    expect((await env.calendar.byId(event.id))!.ownLocation, 'Lab 2');
    expect((await env.calendar.byId(other.id))!.ownLocation, isNull);
  });

  testWidgets('a typed place can be for all, then cleared', (tester) async {
    final Env env = Env(now: now);
    final CalendarEvent event = await _add(env, '2025-12-25');
    final CalendarEvent other = await _add(env, '2026-01-01');
    await _open(tester, env, event.id);
    await tester.enterText(find.byType(TextField), 'Lab 2');
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('All with this name'));
    await tester.pump();
    await _done(tester);
    expect((await env.calendar.byId(other.id))!.ownLocation, 'Lab 2');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await _done(tester);
    expect((await env.calendar.byId(event.id))!.ownLocation, isNull);
    expect((await env.calendar.byId(other.id))!.ownLocation, isNull);
  });

  testWidgets('fits in dark with large text', (tester) async {
    final Env env = Env(now: now);
    final CalendarEvent event = await _add(
      env,
      '2025-12-25',
      location: 'A long place name, Some long street 123, Kathmandu',
    );
    await _add(env, '2026-01-01');
    await _open(
      tester,
      env,
      event.id,
      theme: AuroraThemeData.dark(),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });

  test('a place is short in lists', () {
    expect(shortPlace('Room 4, Main block'), 'Room 4');
    expect(shortPlace('https://meet.example.com/abc'), 'Online');
    expect(shortPlace(' '), isNull);
    expect(webLinkIn('see http://example.com'), isNull);
    expect(webLinkIn('(https://example.com/a).'), 'https://example.com/a');
  });
}
