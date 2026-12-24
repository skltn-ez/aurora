import 'package:aurora/app_providers.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/web_app/side_menu.dart';
import 'package:aurora/web_app/web_buttons.dart';
import 'package:aurora/web_app/web_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('lost dims the page and Talk, keeps opened pages and retries', (
    WidgetTester tester,
  ) async {
    final FakeSession second = FakeSession();
    addTearDown(() => tester.runAsync(second.dispose));
    final ({FakeBrowserLink link, FakeSession session, dynamic history}) app =
        await pumpConnected(
          tester,
          hash: '#/money',
          later: <FakeSession>[second],
        );
    expect(find.byType(MoneyPage), findsOneWidget);

    final Finder box = find.descendant(
      of: find.byKey(const ValueKey<String>('talk-box')),
      matching: find.byType(TextField),
    );
    await openTalk(tester);
    await tester.enterText(box, 'half typed');
    await tester.pump();

    // Money is opened; Food is not.
    app.link.emit(
      BrowserLinkState(
        BrowserLinkStage.lost,
        lastSynced: DateTime(2026, 12, 24, 11, 42),
      ),
    );
    await settle(tester);
    expect(find.text("I can't reach your phone"), findsOneWidget);
    expect(find.text('Not in sync'), findsOneWidget);
    expect(find.text('Last synced 11:42'), findsOneWidget);

    final WebMenuRow food = tester.widget<WebMenuRow>(
      find.byWidgetPredicate(
        (Widget w) => w is WebMenuRow && w.label == 'Food',
      ),
    );
    final WebMenuRow money = tester.widget<WebMenuRow>(
      find.byWidgetPredicate(
        (Widget w) => w is WebMenuRow && w.label == 'Money',
      ),
    );
    expect(food.enabled, isFalse);
    expect(money.enabled, isTrue);

    final Iterable<IgnorePointer> blocked = tester
        .widgetList<IgnorePointer>(find.byType(IgnorePointer))
        .where((IgnorePointer p) => p.ignoring);
    expect(blocked, isNotEmpty);
    final Iterable<Opacity> faded = tester
        .widgetList<Opacity>(find.byType(Opacity))
        .where((Opacity o) => o.opacity <= 0.5);
    expect(faded, isNotEmpty);
    final AnimatedOpacity talk = tester.widget<AnimatedOpacity>(
      find
          .descendant(
            of: find.byKey(const ValueKey<String>('web-talk-window')),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
    expect(talk.opacity, 0.5);

    await tester.tap(find.text('Try again').first);
    await tester.pump();
    expect(app.link.retries, 1);

    app.link.emit(const BrowserLinkState(BrowserLinkStage.lost, trying: true));
    await settle(tester);
    expect(find.text('Trying…'), findsWidgets);

    app.link.emit(const BrowserLinkState(BrowserLinkStage.connected));
    await flush(tester);
    // The old database is dead after a drop: the pages read the new one.
    expect(app.session.closed, isTrue);
    expect(second.closed, isFalse);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MoneyPage)),
    );
    expect(container.read(databaseProvider), same(second.db));
    expect(find.byType(MoneyPage), findsOneWidget);
    expect(find.text("I can't reach your phone"), findsNothing);
    final TextField field = tester.widget<TextField>(box);
    expect(field.controller!.text, 'half typed');
  });

  testWidgets('Talk stays hidden until its button is pressed', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, size: const Size(1280, 800));
    final Finder window = find.byKey(const ValueKey<String>('web-talk-window'));
    final Finder button = find.byKey(const ValueKey<String>('web-talk-button'));
    // What is really drawn, not what the fade is heading for.
    double shown() => tester
        .widget<FadeTransition>(
          find
              .descendant(of: window, matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    expect(shown(), 0);
    expect(find.bySemanticsLabel('Send'), findsNothing);
    expect(tester.getBottomRight(button), const Offset(1260, 780));
    // Nothing invisible catches clicks where the window would be.
    expect(find.byType(TalkPage).hitTestable(), findsNothing);

    await openTalk(tester);
    expect(shown(), 1);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);
    expect(find.byType(TalkPage).hitTestable(), findsOneWidget);
    expect(tester.getRect(window).overlaps(tester.getRect(button)), isFalse);
    final Finder box = find.descendant(
      of: find.byKey(const ValueKey<String>('talk-box')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(box).focusNode!.hasFocus, isTrue);
    await tester.enterText(box, 'half typed');

    // The page beside it still works.
    await tester.tap(find.text('Money').first);
    await settle(tester);
    expect(find.byType(MoneyPage), findsOneWidget);
    expect(shown(), 1);

    await tester.tap(button);
    await settle(tester);
    expect(shown(), 0);

    await openTalk(tester);
    expect(tester.widget<TextField>(box).controller!.text, 'half typed');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(shown(), 0);
  });

  for (final (Size size, double menu) in <(Size, double)>[
    (const Size(600, 800), 72),
    (const Size(860, 420), 216),
    (const Size(1280, 800), 216),
    (const Size(1920, 1080), 216),
  ]) {
    testWidgets('${size.width} by ${size.height} fits the menu and Talk', (
      WidgetTester tester,
    ) async {
      await pumpConnected(tester, size: size);
      expect(tester.getSize(find.byType(SideMenu)).width, menu);
      await openTalk(tester);
      final Rect talk = tester.getRect(find.byType(TalkPage));
      expect(talk.top, greaterThanOrEqualTo(0));
      expect(talk.left, greaterThanOrEqualTo(0));
      expect(talk.right, size.width - 20);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dark mode and 2.0 text at 1280 show without overflow', (
    WidgetTester tester,
  ) async {
    await pumpConnected(
      tester,
      size: const Size(1280, 800),
      textScale: 2.0,
      brightness: Brightness.dark,
    );
    final BuildContext context = tester.element(find.byType(WebShell));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(context).scale(1), 2.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('light mode also renders every part', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester);
    final BuildContext context = tester.element(find.byType(WebShell));
    expect(Theme.of(context).brightness, Brightness.light);
    expect(tester.takeException(), isNull);
  });
}
