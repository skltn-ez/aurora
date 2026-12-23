import 'package:aurora/app_providers.dart';
import 'package:aurora/ui/insights/analytics_pane.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

/// Pumps [home] as if the phone had a 40 px status bar, and returns the back
/// button's top edge.
Future<double> _backTop(WidgetTester tester, Env env, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 40);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(env, home));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return tester.getRect(find.bySemanticsLabel('Back').first).top;
}

void main() {
  testWidgets('Settings keeps every header below a 40 px status bar', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);

    expect(
      await _backTop(tester, env, const SettingsPage()),
      greaterThanOrEqualTo(40),
    );
    // The list scrolls under the header, not under the status bar.
    expect(
      tester.getRect(find.byType(ListView).first).top,
      greaterThanOrEqualTo(40),
    );

    for (final String pane in settingsPaneTitles.keys) {
      expect(
        await _backTop(
          tester,
          env,
          SettingsPage(
            key: UniqueKey(),
            initialPane: pane,
            analyticsBuilder: (VoidCallback onBack) =>
                AnalyticsPane(onBack: onBack),
          ),
        ),
        greaterThanOrEqualTo(40),
        reason: pane,
      );
    }
  });

  testWidgets('Analytics inside Settings clears the status bar once', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final double top = await _backTop(
      tester,
      env,
      SettingsPage(
        initialPane: 'log',
        analyticsBuilder: (VoidCallback onBack) =>
            AnalyticsPane(onBack: onBack),
      ),
    );
    expect(top, greaterThanOrEqualTo(40));
    // Not the doubled 40: the theme's own 12 px header padding sits on top.
    expect(top, lessThan(40 + 12 + 4));
  });
}
