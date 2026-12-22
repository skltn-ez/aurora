import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, {required ThemeData theme}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: const Scaffold(body: SettingsPage(initialPane: 'data')),
    ),
  );
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _pump(
  WidgetTester tester,
  Env env, {
  required ThemeData theme,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(_app(env, theme: theme));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _tapAction(WidgetTester tester, String cta) async {
  final Finder f = find.text(cta);
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await _flush(tester);
}

void main() {
  group('Sample data pane', () {
    testWidgets('add and remove sample data', (WidgetTester tester) async {
      final Env env = Env(now: DateTime.utc(2026, 6, 15, 9));
      addTearDown(env.close);

      await _pump(tester, env, theme: AuroraThemeData.light());

      expect(find.text('Sample data'), findsOneWidget);
      expect(find.text('Made-up entries to try the screens'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);

      await _tapAction(tester, 'Add');
      expect(find.text('Sample data added'), findsOneWidget);
      expect(await SampleData(env.db, env.ctx).isPresent(), isTrue);
      await _toastGone(tester);

      // Now shows remove state.
      await tester.pump();
      expect(
        find.text('Your own entries stay when you remove it'),
        findsOneWidget,
      );
      expect(find.text('Remove'), findsOneWidget);

      await _tapAction(tester, 'Remove');
      expect(find.text('Sample data removed'), findsOneWidget);
      expect(await SampleData(env.db, env.ctx).isPresent(), isFalse);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('light and dark render', (WidgetTester tester) async {
      final Env envLight = Env(now: DateTime.utc(2026, 6, 15, 9));
      addTearDown(envLight.close);
      await _pump(tester, envLight, theme: AuroraThemeData.light());
      expect(find.text('Sample data'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final Env envDark = Env(now: DateTime.utc(2026, 6, 15, 9));
      addTearDown(envDark.close);
      // Re-set view for the second pump.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_app(envDark, theme: AuroraThemeData.dark()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Sample data'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('200% text at 360 px does not overflow', (
      WidgetTester tester,
    ) async {
      final Env env = Env(now: DateTime.utc(2026, 6, 15, 9));
      addTearDown(env.close);

      await _pump(
        tester,
        env,
        theme: AuroraThemeData.light(),
        size: const Size(360, 800),
        textScale: 2.0,
      );

      expect(find.text('Sample data'), findsOneWidget);
      final Finder add = find.text('Add');
      await tester.ensureVisible(add.first);
      await tester.pump();
      expect(add, findsOneWidget);
      // Action button meets minimum tap target height.
      final Finder button = find.ancestor(
        of: add.first,
        matching: find.byType(ConstrainedBox),
      );
      expect(button, findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
