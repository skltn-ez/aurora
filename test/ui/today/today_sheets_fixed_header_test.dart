import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/event_sheet.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final DateTime _now = DateTime.utc(2025, 12, 22, 9);

/// A page with one button that opens the sheet with its own context.
Widget _opener(void Function(BuildContext context) open) {
  return Scaffold(
    body: Builder(
      builder: (BuildContext context) => Center(
        child: TextButton(
          onPressed: () => open(context),
          child: const Text('open'),
        ),
      ),
    ),
  );
}

/// The app shell the sheets are opened inside, with a fixed text scale.
Widget _app(
  Env env,
  Widget home, {
  double textScale = 1.0,
  bool writes = false,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (writes) calendarWritesEnabledProvider.overrideWithValue(true),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: home,
    ),
  );
}

/// Pumps the app at [size] and shows the sheet behind the opener button.
Future<Env> _showSheet(
  WidgetTester tester,
  void Function(BuildContext context) open, {
  required Size size,
  double textScale = 1.0,
  bool writes = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: _now);
  await tester.pumpWidget(
    _app(env, _opener(open), textScale: textScale, writes: writes),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return env;
}

/// The round close button inside the sheet's fixed header.
Finder _closeButton() => find.descendant(
  of: find.byType(AuroraSheetBody),
  matching: find.bySemanticsLabel('Close'),
);

/// Drags the sheet's scrolling body up by 200 px from [from].
Future<void> _dragBodyUp(WidgetTester tester, Finder from) async {
  await tester.dragFrom(tester.getCenter(from), const Offset(0, -200));
  await tester.pumpAndSettle();
}

void main() {
  group('task sheet keeps its header', () {
    testWidgets('dragging the content up keeps the close button in place', (
      WidgetTester tester,
    ) async {
      await _showSheet(
        tester,
        (BuildContext context) => showTaskSheet(context),
        size: const Size(411, 660),
      );

      final Offset before = tester.getTopLeft(_closeButton());
      await _dragBodyUp(tester, find.text('Day'));

      expect(tester.getTopLeft(_closeButton()), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('main button works after scrolling the body', (
      WidgetTester tester,
    ) async {
      final Env env = await _showSheet(
        tester,
        (BuildContext context) => showTaskSheet(context),
        size: const Size(411, 660),
      );

      await tester.enterText(find.byType(TextField).first, 'Call the dentist');
      await tester.pump();
      await _dragBodyUp(tester, find.text('Day'));
      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();

      final List<TaskOccurrence> created = await env.tasks.occurrencesBetween(
        '2025-12-22',
        '2025-12-22',
      );
      expect(created.single.task.title, 'Call the dentist');
      expect(tester.takeException(), isNull);
    });

    for (final double scale in <double>[1.0, 2.0]) {
      testWidgets('no overflow at text scale $scale', (
        WidgetTester tester,
      ) async {
        await _showSheet(
          tester,
          (BuildContext context) => showTaskSheet(context),
          size: const Size(360, 740),
          textScale: scale,
        );

        expect(_closeButton(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('event sheet keeps its header', () {
    /// A dentist event in two calendars, so the sheet has something to scroll.
    Future<Env> openEvent(WidgetTester tester, {double textScale = 1.0}) async {
      final Env env = Env(now: _now);
      final CalendarEvent dentist = await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-22',
        startMinutes: 10 * 60,
        endMinutes: 10 * 60 + 45,
        source: 'google',
        who: 'user',
      );
      await env.calendar.upsertEvent(
        title: 'Lunch',
        day: '2025-12-22',
        startMinutes: 13 * 60,
        source: 'phone',
        who: 'user',
      );
      tester.view.physicalSize = const Size(411, 660);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          env,
          _opener(
            (BuildContext context) => showEventSheet(context, dentist.id),
          ),
          textScale: textScale,
          writes: true,
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await env.close();
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return env;
    }

    testWidgets('dragging the content up keeps the close button in place', (
      WidgetTester tester,
    ) async {
      await openEvent(tester);

      final Offset before = tester.getTopLeft(_closeButton());
      await _dragBodyUp(tester, find.text('Remind me this early'));

      expect(tester.getTopLeft(_closeButton()), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('main button works after scrolling the body', (
      WidgetTester tester,
    ) async {
      await openEvent(tester);

      await _dragBodyUp(tester, find.text('Remind me this early'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Dentist'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final double scale in <double>[1.0, 2.0]) {
      testWidgets('no overflow at text scale $scale', (
        WidgetTester tester,
      ) async {
        await openEvent(tester, textScale: scale);

        expect(_closeButton(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
