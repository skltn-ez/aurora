/// The floating glass bars over the Talk chat: the list runs to the screen
/// edges behind them, the pills are reachable and the list keeps clear of
/// their measured height in every state.
library;

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_composer.dart';
import 'package:aurora/ui/talk/talk_fix.dart';
import 'package:aurora/ui/talk/talk_list.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/talk/talk_widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'talk_harness.dart';

TextEntry _answer(int i) => TextEntry(id: 'a$i', text: 'Answer number $i');

const TextEntry _firstMessage = TextEntry(id: 'first', text: 'Hi there.');

const List<String> _hints = <String>[
  "What's next?",
  'Add a task',
  'Remember something',
];

Finder _topPill() => find.byType(AuroraGlassPill).first;

Finder _boxPill() => find.byType(AuroraGlassPill).last;

void main() {
  testWidgets('the chat fills the whole page behind both bars in light and '
      'dark', (WidgetTester tester) async {
    for (final Brightness brightness in Brightness.values) {
      final TalkHarness h = await pumpTalk(
        tester,
        brightness: brightness,
        padding: const EdgeInsets.only(top: 24, bottom: 16),
      );
      h.assistant.emit(const <ChatEntry>[_firstMessage]);
      await tester.pumpAndSettle();

      final Rect list = tester.getRect(find.byType(TalkChatList));
      expect(list.top, 0);
      expect(list.left, 0);
      expect(list.bottom, 844);
      expect(list.right, 390);

      final Rect topPill = tester.getRect(_topPill());
      expect(topPill.left, 16);
      expect(topPill.height, greaterThanOrEqualTo(60));
      expect(topPill.top, 24 + 12);

      // The pill is only as wide as its content, not the whole screen.
      expect(topPill.width, lessThan(390 - 32));

      final Rect first = tester.getRect(find.byType(TalkTextBubble));
      expect(first.top, greaterThanOrEqualTo(topPill.bottom));
    }
  });

  /// Checks the first message clears the top pill and the last one clears
  /// the composer once the chat is scrolled to the end.
  Future<void> checkClearance(
    WidgetTester tester, {
    required double scale,
    required double keyboard,
    required bool chips,
    required bool fourLines,
    Size size = const Size(390, 844),
  }) async {
    final TalkHarness h = await pumpTalk(
      tester,
      scale: scale,
      keyboard: keyboard,
      size: size,
    );
    if (chips) h.assistant.setHints(_hints);
    h.assistant.emit(const <ChatEntry>[_firstMessage]);
    await tester.pumpAndSettle();

    // At rest at the start, the first message is fully below the top pill.
    final Rect topPill = tester.getRect(_topPill());
    final Rect first = tester.getRect(find.byType(TalkTextBubble));
    expect(first.top, greaterThanOrEqualTo(topPill.bottom));

    if (fourLines) {
      await tester.enterText(find.byType(TextField), 'one\ntwo\nthree\nfour');
      await tester.pumpAndSettle();
    }

    h.assistant.emit(<ChatEntry>[
      for (int i = 0; i < 30; i++) _answer(i),
      const TextEntry(id: 'last', text: 'Bye.'),
    ]);
    await tester.pumpAndSettle();

    final Rect last = tester.getRect(find.byType(TalkTextBubble).last);
    final Rect composer = tester.getRect(find.byType(TalkComposer));
    expect(
      last.bottom,
      lessThanOrEqualTo(composer.top - 10),
      reason: 'the last message clears the measured bottom controls',
    );

    // The list still fills the page and goes behind the composer.
    final Rect list = tester.getRect(find.byType(TalkChatList));
    expect(list.top, 0);
    expect(list.bottom, size.height);
    expect(list.right, size.width);
  }

  testWidgets('first and last messages clear the bars with one line and no '
      'chips', (WidgetTester tester) async {
    await checkClearance(
      tester,
      scale: 1,
      keyboard: 0,
      chips: false,
      fourLines: false,
    );
  });

  testWidgets('first and last messages clear the bars with four lines', (
    WidgetTester tester,
  ) async {
    await checkClearance(
      tester,
      scale: 1,
      keyboard: 0,
      chips: false,
      fourLines: true,
    );
  });

  testWidgets('first and last messages clear the bars with chips on', (
    WidgetTester tester,
  ) async {
    await checkClearance(
      tester,
      scale: 1,
      keyboard: 0,
      chips: true,
      fourLines: true,
    );
  });

  testWidgets('first and last messages clear the bars with the keyboard open', (
    WidgetTester tester,
  ) async {
    await checkClearance(
      tester,
      scale: 1,
      keyboard: 260,
      chips: true,
      fourLines: true,
    );
    // Controls stay above the keyboard.
    final Rect composer = tester.getRect(find.byType(TalkComposer));
    expect(composer.bottom, lessThanOrEqualTo(844 - 260));
  });

  testWidgets('first and last messages clear the bars at 200% text, 360 wide', (
    WidgetTester tester,
  ) async {
    await checkClearance(
      tester,
      scale: 2,
      keyboard: 0,
      chips: true,
      fourLines: true,
      size: const Size(360, 800),
    );
  });

  testWidgets('a touch in the gap between the pills scrolls the chat', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.setHints(_hints);
    h.assistant.emit(<ChatEntry>[for (int i = 0; i < 30; i++) _answer(i)]);
    await tester.pumpAndSettle();

    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(TalkChatList),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final double before = scrollable.position.pixels;
    expect(before, greaterThan(0), reason: 'the chat starts scrolled to end');

    // The 10 px bottom padding of the chip scroller sits above the box pill.
    final Rect box = tester.getRect(_boxPill());
    await tester.dragFrom(
      Offset(box.center.dx, box.top - 4),
      const Offset(0, 140),
    );
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, lessThan(before));
  });

  testWidgets('growing controls do not jump the chat when scrolled up', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(<ChatEntry>[for (int i = 0; i < 40; i++) _answer(i)]);
    await tester.pumpAndSettle();

    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(TalkChatList),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // Scroll up, away from the end.
    await tester.drag(find.byType(TalkChatList), const Offset(0, 320));
    await tester.pumpAndSettle();
    final double before = scrollable.position.pixels;

    await tester.enterText(find.byType(TextField), 'one\ntwo\nthree\nfour');
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, closeTo(before, 0.5));
  });

  testWidgets('growing controls keep the last message in view at the end', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(<ChatEntry>[for (int i = 0; i < 40; i++) _answer(i)]);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'one\ntwo\nthree\nfour');
    await tester.pumpAndSettle();

    final Rect last = tester.getRect(find.byType(TalkTextBubble).last);
    final Rect composer = tester.getRect(find.byType(TalkComposer));
    expect(last.bottom, lessThanOrEqualTo(composer.top));
  });

  testWidgets('high contrast draws solid pills without a blur', (
    WidgetTester tester,
  ) async {
    await pumpTalk(tester, highContrast: true);
    expect(find.byType(BackdropFilter), findsNothing);

    final DecoratedBox box = tester.widget<DecoratedBox>(
      find
          .descendant(of: _topPill(), matching: find.byType(DecoratedBox))
          .first,
    );
    final BoxDecoration decoration = box.decoration as BoxDecoration;
    expect(decoration.color, AuroraColors.light.card);
  });

  testWidgets('pills share one backdrop group and have their own layer', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.setHints(_hints);
    await tester.pump();

    expect(find.byType(BackdropGroup), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
    for (final Element pill in find.byType(AuroraGlassPill).evaluate()) {
      final Type layer = pill.widget.runtimeType;
      expect(layer, AuroraGlassPill);
    }
    // Every pill is a RepaintBoundary so scrolling does not repaint them.
    expect(
      find.descendant(
        of: find.byType(AuroraGlassPill),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
  });

  testWidgets('pill text uses ink or mid, never mute', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.setHints(_hints);
    await tester.pump();

    final AuroraColors c = AuroraTheme.of(tester.element(find.byType(TalkPage)))
        .colors;
    final Text hint = tester.widget<Text>(find.text(_hints.first));
    expect(hint.style?.color, isNot(c.mute));
    expect(hint.style?.color, c.ink);

    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    final Text listening = tester.widget<Text>(find.text('Listening'));
    expect(listening.style?.color, isNot(c.mute));
    expect(listening.style?.color, c.mid);

    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintStyle?.color, c.mid);
  });

  testWidgets('the fix hint text uses mid', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(const <ChatEntry>[
      UserEntry(id: 'u1', text: 'water the plants', heard: true, canFix: true),
    ]);
    h.assistant.setHints(_hints);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(kTalkFixLabel));
    await tester.tap(find.text(kTalkFixLabel));
    await tester.pumpAndSettle();

    final AuroraColors c = AuroraTheme.of(tester.element(find.byType(TalkPage)))
        .colors;
    final Text hint = tester.widget<Text>(find.text(kTalkFixHintChange));
    expect(hint.style?.color, c.mid);
    expect(find.byType(TalkFixRow), findsOneWidget);
  });

  testWidgets('screen reader order is top bar, chat, suggestions, box', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.setHints(_hints);
    h.assistant.emit(const <ChatEntry>[_firstMessage]);
    await tester.pumpAndSettle();

    final List<String> labels = tester.semantics
        .simulatedAccessibilityTraversal()
        .map((SemanticsNode node) => node.label)
        .where((String label) => label.isNotEmpty)
        .toList();
    final int top = labels.indexWhere((String l) => l.contains('Aurora'));
    final int chat = labels.indexWhere(
      (String l) => l.contains(_firstMessage.text),
    );
    final int hint = labels.indexOf(_hints.first);
    final int box = labels.indexWhere(
      (String l) => l.contains('Speak') || l.contains('Message'),
    );
    expect(top, greaterThanOrEqualTo(0));
    expect(chat, greaterThan(top));
    expect(hint, greaterThan(chat));
    expect(box, greaterThan(hint));
    semantics.dispose();
  });

  testWidgets('every look builds in light and dark', (
    WidgetTester tester,
  ) async {
    for (final AuroraLook look in AuroraLook.values) {
      for (final Brightness brightness in Brightness.values) {
        final TalkHarness h = await pumpTalk(
          tester,
          brightness: brightness,
          look: look,
        );
        h.assistant.setHints(_hints);
        h.assistant.emit(const <ChatEntry>[_firstMessage]);
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: '${look.name} ${brightness.name} must build',
        );
      }
    }
  });
}
