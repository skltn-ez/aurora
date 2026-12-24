import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/web_app/browser_history_stub.dart';
import 'package:aurora/web_app/online_app.dart';
import 'package:aurora/web_app/online_assistant.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart' as web;
import 'support.dart';

OnlineBrowserState openWith(OnlineState sync) =>
    OnlineBrowserState(OnlineGate.open, sync: sync);

void main() {
  testWidgets('the sync box says In sync, Synced just now, and signs out', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(
        OnlineState(
          stage: OnlineStage.synced,
          lastSynced: DateTime.utc(2026, 12, 24, 11, 42),
        ),
      ),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('In sync'), findsOneWidget);
    expect(find.text('Synced just now'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.byType(TalkPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old sync says Last synced and keeps the local time', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(
        OnlineState(
          stage: OnlineStage.synced,
          lastSynced: DateTime(2026, 12, 24, 11, 30),
        ),
      ),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('Last synced 11:30'), findsOneWidget);
  });

  testWidgets('a session that cannot open says so', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onlineBrowserProvider.overrideWithValue(browser)],
        child: OnlineApp(openSession: (_) => throw StateError('no database')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("couldn't open your things"), findsOneWidget);
  });

  testWidgets('offline shows the waiting count and the right plural', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.waiting, waiting: 2)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('Offline'), findsOneWidget);
    expect(
      find.text("2 changes waiting. They'll sync when you're back online."),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);

    browser.emit(
      openWith(const OnlineState(stage: OnlineStage.waiting, waiting: 1)),
    );
    await web.settle(tester);
    expect(
      find.text("1 change waiting. It'll sync when you're back online."),
      findsOneWidget,
    );
  });

  testWidgets('failing says Couldn\'t sync with Try again and Sign out', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.failing, waiting: 3)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text("Couldn't sync"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await web.settle(tester);
    expect(browser.syncs, 1);
  });

  testWidgets('the page stays usable offline and half-typed Talk is kept', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await web.openTalk(tester);
    final Finder box = find.descendant(
      of: find.byKey(const ValueKey<String>('talk-box')),
      matching: find.byType(TextField),
    );
    await tester.enterText(box, 'half typed');
    await tester.pump();

    browser.emit(
      openWith(const OnlineState(stage: OnlineStage.waiting, waiting: 2)),
    );
    await web.settle(tester);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.byType(TalkPage).hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(box).controller!.text, 'half typed');

    await tester.tap(find.text('Insights'));
    await web.settle(tester);
    expect(find.byType(InsightsPage), findsOneWidget);

    browser.emit(openWith(const OnlineState(stage: OnlineStage.synced)));
    await web.settle(tester);
    expect(find.text('In sync'), findsOneWidget);
    expect(tester.widget<TextField>(box).controller!.text, 'half typed');
  });

  testWidgets('sign out asks first when changes are waiting', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.waiting, waiting: 2)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.tap(find.text('Sign out'));
    await web.settle(tester);
    expect(find.text('Sign out?'), findsOneWidget);
    expect(
      find.text("2 changes aren't online yet. They'll be lost."),
      findsOneWidget,
    );
    await tester.tap(find.text('Stay'));
    await web.settle(tester);
    expect(browser.signOuts, 0);
    expect(find.text('Offline'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await web.settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await web.settle(tester);
    expect(browser.signOuts, 1);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('sign out with one change uses the singular', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.waiting, waiting: 1)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.tap(find.text('Sign out'));
    await web.settle(tester);
    expect(
      find.text("1 change isn't online yet. It'll be lost."),
      findsOneWidget,
    );
  });

  testWidgets('sign out with no waiting changes goes at once', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.tap(find.text('Sign out'));
    await web.settle(tester);
    expect(find.text('Sign out?'), findsNothing);
    expect(browser.signOuts, 1);
  });

  testWidgets('the Simple answers card closes for good', (
    WidgetTester tester,
  ) async {
    final TestSimplePrefs prefs = newPrefs();
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(
      tester,
      browser: browser,
      session: web.FakeSession(),
      prefs: prefs,
    );
    await web.openTalk(tester);
    expect(find.text('Simple answers here'), findsOneWidget);
    expect(
      find.text(
        "Your AI key stays on your phone. I can still add things and tell you "
        "what's next.",
      ),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel('Close').last);
    await web.settle(tester);
    expect(find.text('Simple answers here'), findsNothing);
    expect(prefs.simpleHidden, isTrue);
  });

  testWidgets('Add a receipt opens the blind sheet with its two buttons', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(
      tester,
      browser: browser,
      session: web.FakeSession(),
      history: MemoryBrowserHistory(initialHash: '#/money'),
    );
    expect(find.byType(MoneyPage), findsOneWidget);
    await tester.tap(find.text('Add a receipt'));
    await web.settle(tester);
    expect(find.text("I can't read photos here"), findsOneWidget);
    expect(
      find.text(
        'Your AI reads photos, and its key stays on your phone. Scan the '
        'receipt there, or type it in here.',
      ),
      findsOneWidget,
    );
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await web.settle(tester);
    expect(find.text("I can't read photos here"), findsNothing);
  });

  testWidgets(
    'Add a photo in Talk opens the blind sheet with Say what you ate',
    (WidgetTester tester) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser(
        openWith(const OnlineState(stage: OnlineStage.synced)),
      );
      await pumpOnline(tester, browser: browser, session: web.FakeSession());
      await web.openTalk(tester);
      await tester.tap(find.bySemanticsLabel('Add a photo'));
      await web.settle(tester);
      expect(find.text("I can't read photos here"), findsOneWidget);
      expect(find.text('Say what you ate'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
    },
  );

  testWidgets('Talk says NOAI when the built-in answers run out', (
    WidgetTester tester,
  ) async {
    final RealOnlineSession session = RealOnlineSession();
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(tester, browser: browser, session: session);
    await web.openTalk(tester);
    final Finder box = find.descendant(
      of: find.byKey(const ValueKey<String>('talk-box')),
      matching: find.byType(TextField),
    );
    await tester.tap(box);
    await tester.pump();
    await tester.enterText(box, 'How can I spend less on eating out?');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await web.settle(tester);
    expect(find.text(kOnlineNoAiAnswer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings keeps phone-only panes on the phone', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(
      tester,
      browser: browser,
      session: web.FakeSession(),
      history: MemoryBrowserHistory(initialHash: '#/settings/keys'),
    );
    expect(find.text('Your own keys'), findsOneWidget);
    expect(find.text('This is set on your phone.'), findsOneWidget);
  });

  testWidgets('another colour look is used in the shell', (
    WidgetTester tester,
  ) async {
    final web.FakeSession session = web.FakeSession();
    await tester.runAsync(
      () => SettingsRepository(
        session.db,
        session.clock,
      ).setString(SettingKeys.colourLook, 'plum'),
    );
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      openWith(const OnlineState(stage: OnlineStage.synced)),
    );
    await pumpOnline(tester, browser: browser, session: session);
    final BuildContext context = tester.element(find.byType(TalkPage));
    final AuroraTheme aurora = Theme.of(context).extension<AuroraTheme>()!;
    expect(
      aurora.colors.ground,
      AuroraLook.plum.colors(Brightness.light).ground,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (String name, Size size, double scale, Brightness brightness)
      in <(String, Size, double, Brightness)>[
        ('light 1280', const Size(1280, 800), 1.0, Brightness.light),
        ('dark 1280', const Size(1280, 800), 1.0, Brightness.dark),
        ('600 wide', const Size(600, 800), 1.0, Brightness.light),
        ('860 wide', const Size(860, 800), 1.0, Brightness.light),
        ('1920 wide', const Size(1920, 1080), 1.0, Brightness.light),
        ('2.0 text', const Size(1280, 800), 2.0, Brightness.light),
      ]) {
    testWidgets('online shell fits $name', (WidgetTester tester) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser(
        openWith(const OnlineState(stage: OnlineStage.synced)),
      );
      await pumpOnline(
        tester,
        browser: browser,
        session: web.FakeSession(),
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await web.openTalk(tester);
      expect(find.byType(TalkPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
