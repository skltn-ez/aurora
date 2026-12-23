import 'dart:io';

import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

const String _fromLabel = 'Less, from time';
const String _untilLabel = 'Less, until time';
const String _everyLabel = 'Less, every';
const String _goalLabel = 'Less, daily goal';
const String _timeLabel = 'Less, reminder time';

/// Scrolls to [finder] inside the form first: small screens hide some rows.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

Future<Env> _openNewHabit(WidgetTester tester) async {
  final Env env = Env();
  await tester.pumpWidget(habitApp(env, const HabitsPage()));
  await tester.pumpAndSettle();
  await tester.tap(find.text('New habit'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, 'Walk');
  await tester.pump();
  await _tap(tester, find.text('Count'));
  await tester.pumpAndSettle();
  return env;
}

/// A count habit with a repeat reminder from 8:00 am to 10:30 pm.
Future<void> _withRepeat(WidgetTester tester) async {
  await _tap(tester, find.text('Add a time'));
  await tester.pump();
  await _tap(tester, find.text('Repeat'));
  await tester.pumpAndSettle();
  // 10:00 pm is the default end; two steps take it to 10:30 pm.
  await _tap(tester, find.bySemanticsLabel('More, until time'));
  await tester.pump();
  await _tap(tester, find.bySemanticsLabel('More, until time'));
  await tester.pumpAndSettle();
}

double _minusX(WidgetTester tester, String label) =>
    tester.getTopLeft(find.bySemanticsLabel(label)).dx;

double _minusTop(WidgetTester tester, String label) =>
    tester.getTopLeft(find.bySemanticsLabel(label)).dy;

void _expectOneColumn(WidgetTester tester, List<String> labels) {
  final double first = _minusX(tester, labels.first);
  for (final String label in labels) {
    expect(
      _minusX(tester, label),
      moreOrLessEquals(first, epsilon: 0.01),
      reason: 'the minus button of "$label" sits in the shared column',
    );
    // The plus button is one value column away from the minus one.
    final Rect minus = tester.getRect(find.bySemanticsLabel(label));
    final Rect plus = tester.getRect(
      find.bySemanticsLabel(label.replaceFirst('Less, ', 'More, ')),
    );
    expect(
      plus.left,
      moreOrLessEquals(minus.right + 92, epsilon: 4.01),
      reason: 'the plus button of "$label" shares one x',
    );
  }
}

void main() {
  // The real font: the test font is far wider and would wrap these rows.
  setUpAll(() async {
    final bytes = File('assets/fonts/AlbertSans.ttf').readAsBytesSync();
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  });

  testWidgets('Save stays in view while the fields scroll', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(411, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _openNewHabit(tester);
    addTearDown(env.close);
    await _withRepeat(tester);
    final Finder save = find.text('Add habit');
    final Rect before = tester.getRect(save);
    expect(before.bottom, lessThan(660));
    await tester.drag(find.text('Repeat on'), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(tester.getRect(save), before);
  });

  for (final Size size in const <Size>[Size(360, 740), Size(411, 890)]) {
    final String name = '${size.width.round()}x${size.height.round()}';

    testWidgets('every stepper shares one column with Repeat, $name', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _openNewHabit(tester);
      addTearDown(env.close);

      await _withRepeat(tester);
      expect(find.text('8:00 am'), findsOneWidget);
      expect(find.text('10:30 pm'), findsOneWidget);

      _expectOneColumn(tester, <String>[
        _goalLabel,
        _fromLabel,
        _untilLabel,
        _everyLabel,
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('every stepper shares one column with Once, $name', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _openNewHabit(tester);
      addTearDown(env.close);

      await _tap(tester, find.text('Add a time'));
      await tester.pumpAndSettle();
      expect(find.text('8:00 am'), findsOneWidget);

      _expectOneColumn(tester, <String>[_goalLabel, _timeLabel]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the close button stays put while the body scrolls, $name', (
      WidgetTester tester,
    ) async {
      // Short enough that there is something to scroll.
      tester.view.physicalSize = Size(size.width, 660);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _openNewHabit(tester);
      addTearDown(env.close);
      await _withRepeat(tester);

      final Rect before = tester.getRect(find.byIcon(Icons.close));
      final double bodyTop = _minusTop(tester, _fromLabel);

      // The form is at its end after setting the reminder: scroll back up
      // from a control that is on screen.
      await tester.dragFrom(
        tester.getCenter(find.bySemanticsLabel(_fromLabel)),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();

      expect(
        _minusTop(tester, _fromLabel),
        greaterThan(bodyTop),
        reason: 'the form body did scroll',
      );
      expect(
        tester.getRect(find.byIcon(Icons.close)),
        before,
        reason: 'the name and close row is fixed',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Remove sits in the reminder heading row, $name', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _openNewHabit(tester);
      addTearDown(env.close);
      await _withRepeat(tester);

      final Rect heading = tester.getRect(find.text('Remind me'));
      final Rect remove = tester.getRect(find.text('Remove'));
      expect(
        remove.center.dy,
        moreOrLessEquals(heading.center.dy, epsilon: 12),
        reason: 'Remove shares the heading line, not a stepper row',
      );
      // The word's right edge lines up with the plus buttons above it.
      final Rect plus = tester.getRect(find.bySemanticsLabel('More, every'));
      expect(
        remove.right,
        moreOrLessEquals(plus.right, epsilon: 2.5),
        reason: 'Remove needs no right padding',
      );
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('Remove'),
                    matching: find.byType(AuroraPressable),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(44),
      );
      expect(tester.takeException(), isNull);
    });

    for (final Brightness brightness in Brightness.values) {
      for (final double scale in const <double>[1.0, 2.0]) {
        testWidgets('the form never overflows at ${scale}x, '
            '${brightness.name}, $name', (WidgetTester tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final Env env = Env();
          addTearDown(env.close);
          await tester.pumpWidget(
            habitApp(
              env,
              const HabitsPage(),
              brightness: brightness,
              textScale: scale,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('New habit'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).first, 'Walk');
          await tester.pump();
          await _tap(tester, find.text('Routine'));
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Count'));
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Add a time'));
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Repeat'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('15 reminders a day'), findsOneWidget);
        });
      }
    }
  }
}
