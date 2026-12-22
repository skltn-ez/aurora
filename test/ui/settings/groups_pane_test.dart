import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/groups_pane.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home, {bool dark = false}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _pumpPane(
  WidgetTester tester,
  Env env, {
  Size size = const Size(390, 844),
  bool dark = false,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          // The Settings page scrolls its panes.
          child: const Scaffold(
            body: SingleChildScrollView(child: GroupsPane()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('Groups pane', () {
    testWidgets('shows groups with open task counts and add row', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final TaskGroup study = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      await env.groups.createGroup(name: 'Work', color: kGroupColors[1].$2);

      // Study: one open one-off, one done one-off (not counted), one repeating (counts once).
      await env.tasks.createTask(
        title: 'Essay',
        day: '2025-12-22',
        groupId: study.id,
      );
      final Task done = await env.tasks.createTask(
        title: 'Old',
        day: '2025-12-21',
        groupId: study.id,
      );
      await env.tasks.setDone(done.id, '2025-12-21', true);
      await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        groupId: study.id,
        repeat: 'day',
      );
      // Work: no tasks.

      await _pumpPane(tester, env);

      expect(find.text('Study'), findsOneWidget);
      expect(find.text('Work'), findsOneWidget);
      expect(find.text('2 tasks to do'), findsOneWidget); // essay + repeating
      expect(find.text('0 tasks to do'), findsOneWidget);
      expect(find.bySemanticsLabel('Change Study'), findsOneWidget);
      expect(find.text('New group'), findsOneWidget);
      expect(find.text('With its own colour'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('counts update when tasks change and single count label', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final TaskGroup study = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      await env.tasks.createTask(
        title: 'Essay',
        day: '2025-12-22',
        groupId: study.id,
      );

      await _pumpPane(tester, env);
      expect(find.text('1 task to do'), findsOneWidget);

      await tester.runAsync(
        () => env.tasks.createTask(
          title: 'Lab',
          day: '2025-12-22',
          groupId: study.id,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('2 tasks to do'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Change and Add open the group sheet', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.groups.createGroup(name: 'Study', color: kGroupColors.first.$2);

      await _pumpPane(tester, env);
      await tester.tap(find.bySemanticsLabel('Change Study'));
      await tester.pumpAndSettle();
      expect(find.text('Change group'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      // The row on the pane and the title of the sheet.
      expect(find.text('New group'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings list shows Task groups entry and now label', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.groups.createGroup(name: 'Study', color: kGroupColors.first.$2);
      await env.groups.createGroup(name: 'Work', color: kGroupColors[1].$2);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(env, const SettingsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Task groups'), findsOneWidget);
      expect(find.text('Study, Work'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings list shows None yet when no groups', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(env, const SettingsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Task groups'), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders in light and dark at 200% without overflow', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.groups.createGroup(name: 'Study', color: kGroupColors.first.$2);

      for (final bool dark in <bool>[false, true]) {
        await _pumpPane(
          tester,
          env,
          dark: dark,
          size: const Size(360, 800),
          textScale: 2.0,
        );
        expect(find.text('Study'), findsOneWidget);
        expect(find.text('New group'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
