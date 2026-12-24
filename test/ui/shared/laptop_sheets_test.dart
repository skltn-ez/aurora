/// Three different D sheets and the shared toast under the laptop layout at
/// both laptop widths, both looks and both text scales.
library;

import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_form.dart';
import 'package:aurora/ui/money/add_money_sheet.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:aurora/ui/today/today_toast.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Future<void> _seedTask(Env env) async {
  await env.tasks.createTask(
    title: 'Call mum about the weekend',
    day: '2025-12-22',
    timeMinutes: 9 * 60 + 30,
  );
}

Widget _app(
  Env env,
  Widget home, {
  required Brightness brightness,
  required double scale,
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
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        );
      },
      home: LaptopLayout(child: home),
    ),
  );
}

Widget _opener(void Function(BuildContext context) open) {
  return Builder(
    builder: (BuildContext context) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      );
    },
  );
}

Future<void> _scrollSheet(WidgetTester tester) async {
  for (final ScrollableState one
      in tester.stateList<ScrollableState>(find.byType(Scrollable)).toList()) {
    while (one.mounted && one.position.extentAfter > 0) {
      final ScrollPosition at = one.position;
      at.jumpTo((at.pixels + 250).clamp(0.0, at.maxScrollExtent));
      await tester.pump();
    }
  }
  await tester.pump();
}

void main() {
  setUpAll(() async {
    final ByteData bytes = ByteData.sublistView(
      File('assets/fonts/AlbertSans.ttf').readAsBytesSync(),
    );
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(bytes))).load();
  });

  final List<String> sheets = <String>['Task', 'Add money', 'New habit'];

  for (final String sheet in sheets) {
    testWidgets('$sheet sheet fits as a laptop window', (
      WidgetTester tester,
    ) async {
      final List<({Size size, double scale, Brightness brightness})> cases =
          <({Size size, double scale, Brightness brightness})>[
            for (final Brightness b in Brightness.values) ...<
              ({Size size, double scale, Brightness brightness})
            >[
              (size: const Size(716, 800), scale: 1, brightness: b),
              (size: const Size(1350, 1000), scale: 1, brightness: b),
              (size: const Size(716, 800), scale: 2, brightness: b),
            ],
          ];

      for (final one in cases) {
        final Env env = Env();
        addTearDown(env.close);
        await _seedTask(env);
        tester.view.physicalSize = one.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        late Future<void> Function(BuildContext) open;
        late String expected;
        switch (sheet) {
          case 'Task':
            final Task task = (await env.db.select(env.db.tasks).get()).first;
            open = (BuildContext context) =>
                showTaskSheet(context, taskId: task.id, day: '2025-12-22');
            expected = 'Mark as done';
          case 'Add money':
            open = (BuildContext context) => showAddMoneySheet(context);
            expected = 'Add expense';
          case 'New habit':
            open = (BuildContext context) => showHabitForm(context);
            expected = 'Give it a name first';
        }

        await tester.pumpWidget(
          _app(
            env,
            _opener((BuildContext context) => open(context)),
            brightness: one.brightness,
            scale: one.scale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final Finder surface = find.byType(AuroraBottomSheet);
        expect(surface, findsOneWidget);
        final Size window = tester.getSize(surface);
        expect(window.width, 460);
        expect(window.height, lessThanOrEqualTo(752));
        expect(window.height, lessThanOrEqualTo(one.size.height - 48));
        expect(find.text(expected), findsWidgets);
        await _scrollSheet(tester);
        expect(
          tester.takeException(),
          isNull,
          reason:
              '$sheet at ${one.size.width.toInt()}x'
              '${one.size.height.toInt()}, ${one.scale}x, '
              '${one.brightness.name}',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('laptop sheet closes on Escape and outside only when it can', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(716, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(
      _app(
        env,
        _opener((BuildContext context) {
          showAuroraBottomSheet<void>(
            context: context,
            semanticLabel: 'Example',
            builder: (BuildContext sheetContext) => const Padding(
              padding: EdgeInsets.all(20),
              child: Text('A short sheet'),
            ),
          );
        }),
        brightness: Brightness.light,
        scale: 1,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('A short sheet'), findsOneWidget);

    // Dragging the window does not close it: the laptop sheet has no drag
    // strip.
    await tester.drag(find.text('A short sheet'), const Offset(0, 260));
    await tester.pumpAndSettle();
    expect(find.text('A short sheet'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('A short sheet'), findsNothing);

    // A sheet that cannot be dragged closed cannot be dismissed by Escape or
    // by a click outside either.
    await tester.pumpWidget(
      _app(
        env,
        _opener((BuildContext context) {
          showAuroraBottomSheet<void>(
            context: context,
            semanticLabel: 'Locked',
            enableDrag: false,
            builder: (BuildContext sheetContext) => Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text('Locked sheet'),
                  AuroraPillButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
          );
        }),
        brightness: Brightness.light,
        scale: 1,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Locked sheet'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Locked sheet'), findsNothing);

    // A dismissible sheet closes on a click outside.
    await tester.pumpWidget(
      _app(
        env,
        _opener((BuildContext context) {
          showAuroraBottomSheet<void>(
            context: context,
            semanticLabel: 'Tap outside',
            builder: (BuildContext sheetContext) => const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Tap outside sheet'),
            ),
          );
        }),
        brightness: Brightness.light,
        scale: 1,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Tap outside sheet'), findsNothing);
  });

  testWidgets('laptop toasts are 440 wide, centred and 24 from the bottom', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(716, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(
      _app(
        env,
        _opener((BuildContext context) {
          showTodayToast(context, message: 'Task added');
        }),
        brightness: Brightness.light,
        scale: 1,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final Finder toast = find.byKey(
      const ValueKey<String>('aurora-toast-surface'),
    );
    expect(toast, findsOneWidget);
    final Rect box = tester.getRect(toast);
    expect(box.width, 440);
    expect(box.center.dx, 358);
    expect(box.bottom, 776);
  });
}
