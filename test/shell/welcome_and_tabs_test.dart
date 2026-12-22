import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Mounts the whole app over [env].
Future<void> _mount(WidgetTester tester, ShellEnv env) async {
  await tester.pumpWidget(
    AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
  );
  await settle(tester);
}

/// Tears the tree and the database down at the end of a test.
void _teardown(WidgetTester tester, Env data) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => data.close());
  });
}

/// The selected dock tab, read from the provider.
int _tab(WidgetTester tester) {
  final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(ShellScreen)),
  );
  return container.read(shellTabProvider);
}

/// Taps the first Welcome button until the first run is over.
Future<void> _walkWelcome(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    final Finder next = find.byWidgetPredicate(
      (Widget w) =>
          w is Text &&
          const <String>{
            'Get started',
            'Continue',
            'Start my day',
          }.contains(w.data),
    );
    if (next.evaluate().isEmpty) return;
    await tester.tap(next.first);
    await settle(tester);
  }
}

void main() {
  group('first start', () {
    testWidgets('Welcome is shown until it is finished, then never again', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final ShellEnv env = buildShellEnv(data);

      await _mount(tester, env);
      expect(find.text('Get started'), findsOneWidget);
      expect(find.byType(ShellScreen), findsNothing);

      await _walkWelcome(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(ShellScreen), findsOneWidget);
      final bool done = await tester.runAsync(
        () => data.settings.getBool(ShellKeys.welcomeDone),
      ) as bool;
      expect(done, isTrue);

      // A restart: the same database opens straight to the tabs.
      await tester.pumpWidget(const SizedBox());
      await _mount(tester, env);
      expect(find.text('Get started'), findsNothing);
      expect(find.byType(ShellScreen), findsOneWidget);
    });
  });

  group('tabs', () {
    testWidgets('the dock switches tabs and Today is the first one', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      await tester.runAsync(
        () => data.settings.setBool(ShellKeys.welcomeDone, true),
      );
      await _mount(tester, buildShellEnv(data));

      expect(find.byType(TodayPage), findsOneWidget);
      expect(_tab(tester), ShellTabIndex.today);

      await tester.tap(find.text('Food').first);
      await settle(tester);
      expect(_tab(tester), ShellTabIndex.food);
      expect(find.byType(FoodPage), findsOneWidget);
    });

    testWidgets('back on another tab goes to Today before leaving', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      await tester.runAsync(
        () => data.settings.setBool(ShellKeys.welcomeDone, true),
      );
      await _mount(tester, buildShellEnv(data));

      await tester.tap(find.text('Money').first);
      await settle(tester);
      expect(_tab(tester), ShellTabIndex.money);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(_tab(tester), ShellTabIndex.today);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tabs keep their state when another tab is shown', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      await tester.runAsync(
        () => data.settings.setBool(ShellKeys.welcomeDone, true),
      );
      await _mount(tester, buildShellEnv(data));

      final Finder today = find.byType(TodayPage, skipOffstage: false);
      final Element before = tester.element(today);
      await tester.tap(find.text('Insights').first);
      await settle(tester);
      expect(_tab(tester), ShellTabIndex.insights);

      // The Today page is still the same element: it was kept, not rebuilt.
      expect(tester.element(today), same(before));
    });
  });
}
