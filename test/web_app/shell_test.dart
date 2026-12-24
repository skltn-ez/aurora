import 'dart:ui' show PointerDeviceKind;

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/web_app/browser_history_stub.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:aurora/web_app/web_buttons.dart';
import 'package:aurora/web_app/web_shell.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('the menu lists every page and the sync box says In sync', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester);
    for (final String label in <String>[
      'Today',
      'Calendar',
      'Habits',
      'Food',
      'Money',
      'Wishlist',
      'Insights',
      'Settings',
    ]) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('In sync'), findsOneWidget);
    expect(find.text('With your phone, on your Wi-Fi'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(find.byType(TodayPage), findsOneWidget);
    expect(find.byType(TalkPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a menu row highlights on hover', (WidgetTester tester) async {
    await pumpConnected(tester);
    final Finder food = find.byWidgetPredicate(
      (Widget w) => w is WebMenuRow && w.label == 'Food',
    );
    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(food));
    await tester.pump(const Duration(milliseconds: 200));
    final AnimatedContainer box = tester.widget<AnimatedContainer>(
      find.descendant(of: food, matching: find.byType(AnimatedContainer)).first,
    );
    final BoxDecoration decoration = box.decoration! as BoxDecoration;
    final BuildContext context = tester.element(find.byType(WebShell));
    expect(decoration.color, AuroraTheme.of(context).colors.soft);
  });

  testWidgets('the address hash opens a page after a reload', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, hash: '#/money');
    expect(find.byType(MoneyPage), findsOneWidget);
    expect(find.text('Money'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu taps change the address and Back moves through pages', (
    WidgetTester tester,
  ) async {
    final ({
      FakeBrowserLink link,
      FakeSession session,
      MemoryBrowserHistory history,
    })
    app = await pumpConnected(tester);
    final MemoryBrowserHistory history = app.history;
    await tester.tap(find.text('Insights'));
    await tester.pump();
    expect(history.pushed.last, '#/insights');
    expect(find.byType(InsightsPage), findsOneWidget);

    history.go('#/money');
    await tester.pump();
    expect(find.byType(MoneyPage), findsOneWidget);

    history.go('#/food');
    await tester.pump();
    expect(find.byType(FoodPage), findsOneWidget);
  });

  testWidgets('Settings lists only the panes a computer can change', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, hash: '#/settings');
    expect(find.text('Daily goals'), findsOneWidget);
    expect(find.text('Money'), findsWidgets);
    expect(find.text('Task groups'), findsOneWidget);
    expect(find.text('Memory'), findsOneWidget);
    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Reminders'), findsNothing);
    expect(find.text('Updates'), findsNothing);
    expect(find.text('Your data'), findsNothing);
    expect(find.text('Your own keys'), findsNothing);
  });

  testWidgets('a phone-only pane says where it is set', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, hash: '#/settings/reminders');
    expect(find.text('This is set on your phone.'), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget);
  });

  testWidgets('a page keeps its state while another page is shown', (
    WidgetTester tester,
  ) async {
    await pumpConnected(tester, hash: '#/settings');
    // The name field is the only text field in the root Settings page.
    final Finder rootField = find.byType(TextField).first;
    await tester.enterText(rootField, 'Sam');
    await tester.pump();

    await tester.tap(find.text('Money').first);
    await tester.pump();
    expect(find.byType(MoneyPage), findsOneWidget);
    await tester.tap(find.text('Settings').last);
    await tester.pump();
    final EditableText editable = tester.widget<EditableText>(
      find.byType(EditableText).first,
    );
    expect(editable.controller.text, 'Sam');
  });

  testWidgets('Talk is a panel with Send, Enter sends and Shift+Enter wraps', (
    WidgetTester tester,
  ) async {
    final ({
      FakeBrowserLink link,
      FakeSession session,
      MemoryBrowserHistory history,
    })
    app = await pumpConnected(tester);
    await openTalk(tester);
    expect(find.bySemanticsLabel('Back'), findsNothing);
    expect(find.byIcon(Icons.mic_none), findsNothing);
    expect(find.byIcon(Icons.mic), findsNothing);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);

    final Finder box = find.descendant(
      of: find.byKey(const ValueKey<String>('talk-box')),
      matching: find.byType(TextField),
    );
    await tester.tap(box);
    await tester.pump();
    await tester.enterText(box, 'Remember the milk');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await settle(tester);
    expect(app.session.assistant.entries.first, isA<UserEntry>());
    expect(
      (app.session.assistant.entries.first as UserEntry).text,
      'Remember the milk',
    );

    await tester.enterText(box, 'first');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    final TextField field = tester.widget<TextField>(box);
    expect(field.controller!.text, contains('\n'));
  });
}
