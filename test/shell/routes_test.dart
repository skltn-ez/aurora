import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/insights/analytics_pane.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:go_router/go_router.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Future<ShellEnv> _mountTabs(
  WidgetTester tester,
  Env data, {
  MemoryKeys? keys,
}) async {
  await tester.runAsync(
    () => data.settings.setBool(ShellKeys.welcomeDone, true),
  );
  final ShellEnv env = buildShellEnv(data, keys: keys);
  await tester.pumpWidget(
    AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
  );
  await settle(tester);
  return env;
}

void _teardown(WidgetTester tester, Env data) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => data.close());
  });
}

int _tab(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ShellScreen)))
        .read(shellTabProvider);

void main() {
  testWidgets('Talk opens over the tabs, without the dock, and back returns', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    tester.widget<TodayPage>(find.byType(TodayPage)).onOpenTalk!();
    await settle(tester);
    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.byType(AuroraDock), findsNothing);
    // It opens in the box and never starts the microphone by itself.
    expect(find.text('Listening'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TalkPage), findsNothing);
    expect(find.byType(AuroraDock), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old listen=1 deep link still opens Talk quietly', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    GoRouter.of(tester.element(find.byType(ShellScreen)))
        .push('/talk?listen=1');
    await settle(tester);
    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.text('Listening'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Money opens the Wishlist page and back returns to Money', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    ProviderScope.containerOf(tester.element(find.byType(ShellScreen)))
        .read(shellTabProvider.notifier)
        .select(ShellTabIndex.money);
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Wishlist'));
    await settle(tester);
    expect(find.byType(WishlistPage), findsOneWidget);
    expect(find.byType(AuroraDock), findsNothing);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(WishlistPage), findsNothing);
    expect(find.byType(AuroraDock), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every callback of the Today page leads somewhere real', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    // The camera opens the photo screen only when a saved service can read
    // photos.
    final MemoryKeys keys = MemoryKeys()..saved['claude'] = 'k3y4';
    await tester.runAsync(
      () => data.settings.setString('preferredAgent', 'claude'),
    );
    await _mountTabs(tester, data, keys: keys);

    final TodayPage page = tester.widget<TodayPage>(find.byType(TodayPage));
    await settle(tester);

    page.onOpenHabits!();
    await settle(tester);
    expect(tester.takeException(), isNull, reason: "habits");
    expect(find.byType(HabitsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    page.onOpenSettings!();
    await settle(tester);
    expect(tester.takeException(), isNull, reason: "settings");
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    page.onOpenCamera!();
    await flush(tester);
    expect(tester.takeException(), isNull, reason: "camera");
    expect(find.byType(PhotoPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    page.onOpenFood!();
    await settle(tester);
    expect(tester.takeException(), isNull, reason: "food");
    expect(_tab(tester), ShellTabIndex.food);

    page.onOpenMoney!();
    await settle(tester);
    expect(_tab(tester), ShellTabIndex.money);
    expect(tester.takeException(), isNull, reason: "money");
    page.onOpenAgenda!();
    await settle(tester);
    expect(tester.takeException(), isNull, reason: "agenda");
    expect(find.byType(AgendaPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Calendars opens Settings at the Calendar pane', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    tester.widget<TodayPage>(find.byType(TodayPage)).onOpenCalendars!();
    await settle(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Calendar'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings > Analytics shows the page, and back returns', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);
    await tester.runAsync(
      () => data.tasks.createTask(title: 'Wash scooter', day: data.ctx.today()),
    );

    await tester.tap(find.bySemanticsLabel('Settings').first);
    await settle(tester);
    await tester.ensureVisible(find.text('Analytics'));
    await tester.tap(find.text('Analytics'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.textContaining('Wash scooter'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Back').first);
    await settle(tester);
    expect(find.byType(AnalyticsPane), findsNothing);
    expect(find.text('Your data'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every Settings page opens from the list without an error', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);
    await tester.tap(find.bySemanticsLabel('Settings').first);
    await settle(tester);
    for (final MapEntry<String, String> pane in settingsPaneTitles.entries) {
      // Use on your computer is hidden while there is no link provider.
      if (pane.key == 'web') continue;
      final String title = pane.value;
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: title);
      expect(find.text('What I call you'), findsNothing, reason: title);
      await tester.tap(find.bySemanticsLabel('Back').first);
      await settle(tester);
      expect(find.text('What I call you'), findsOneWidget, reason: title);
    }
  });

  testWidgets('Settings and both Analytics routes clear a 40 px status bar', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    tester.view.padding = const FakeViewPadding(top: 40);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    await tester.tap(find.bySemanticsLabel('Settings').first);
    await settle(tester);
    expect(
      tester.getRect(find.bySemanticsLabel('Back').first).top,
      greaterThanOrEqualTo(40),
    );

    // Analytics opened inside Settings.
    await tester.ensureVisible(find.text('Analytics'));
    await tester.tap(find.text('Analytics'));
    await settle(tester);
    expect(find.byType(AnalyticsPane), findsOneWidget);
    expect(
      tester.getRect(find.bySemanticsLabel('Back').first).top,
      greaterThanOrEqualTo(40),
    );

    // Analytics on its own route, from Insights.
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.text('Insights').first);
    await settle(tester);
    tester.widget<InsightsPage>(find.byType(InsightsPage)).onOpenAnalytics!();
    await settle(tester);
    expect(find.byType(AnalyticsPane), findsOneWidget);
    expect(
      tester.getRect(find.bySemanticsLabel('Back').first).top,
      greaterThanOrEqualTo(40),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Insights opens Analytics and Analytics goes back', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mountTabs(tester, data);

    await tester.tap(find.text('Insights').first);
    await settle(tester);
    expect(_tab(tester), ShellTabIndex.insights);

    tester.widget<InsightsPage>(find.byType(InsightsPage)).onOpenAnalytics!();
    await settle(tester);
    expect(find.byType(AnalyticsPane), findsOneWidget);
    expect(find.byType(AuroraDock), findsNothing);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(AnalyticsPane), findsNothing);
    expect(_tab(tester), ShellTabIndex.insights);
    expect(tester.takeException(), isNull);
  });
}
