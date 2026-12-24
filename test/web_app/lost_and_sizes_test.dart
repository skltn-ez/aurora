import 'package:aurora/app_providers.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/web_app/side_menu.dart';
import 'package:aurora/web_app/web_buttons.dart';
import 'package:aurora/web_app/web_shell.dart';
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
    expect(faded.length, greaterThanOrEqualTo(2));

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

  testWidgets('the talk button opens Talk over the page under 1180', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, size: const Size(1179, 800));
    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('web-talk-button')));
    await settle(tester);
    expect(
      tester.getTopLeft(find.byType(TalkPage)).dx,
      greaterThanOrEqualTo(0),
    );
  });

  for (final (double width, double menu, bool inline)
      in <(double, double, bool)>[
        (600, 72, false),
        (860, 216, false),
        (1180, 216, true),
        (1280, 216, true),
        (1920, 216, true),
      ]) {
    testWidgets('width $width uses the right menu and Talk layout', (
      WidgetTester tester,
    ) async {
      await pumpConnected(tester, size: Size(width, 800));
      expect(tester.getSize(find.byType(SideMenu)).width, menu);
      if (inline) {
        expect(find.byIcon(Icons.chat_bubble_outline), findsNothing);
        expect(tester.getSize(find.byType(TalkPage)).width, 348);
      } else {
        expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
      }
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
