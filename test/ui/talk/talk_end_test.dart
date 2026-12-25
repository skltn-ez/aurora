// The last message always stays above the controls at the bottom, whatever
// changes their height.
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/ui/talk/talk_composer.dart';
import 'package:aurora/ui/talk/talk_list.dart';
import 'package:aurora/ui/talk/talk_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'talk_harness.dart';

List<ChatEntry> _chat(int count) => <ChatEntry>[
  for (int i = 0; i < count; i++)
    TextEntry(id: 'a$i', text: 'Answer number $i. ${'More words. ' * (i % 7)}'),
];

const List<String> _chips = <String>['3 months', '6 months', 'A year'];

void main() {
  void expectEndInView(WidgetTester tester, String reason) {
    final Rect last = tester.getRect(find.byType(TalkTextBubble).last);
    final Rect bar = tester.getRect(find.byType(TalkComposer));
    expect(last.bottom, lessThanOrEqualTo(bar.top), reason: reason);
  }

  testWidgets('answer buttons never cover the last message', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(
      tester,
      padding: const EdgeInsets.only(top: 24, bottom: 16),
    );
    h.assistant.emit(_chat(12));
    await tester.pumpAndSettle();
    expectEndInView(tester, 'at first');

    h.assistant.emit(_chat(14));
    h.assistant.setHints(_chips);
    await tester.pumpAndSettle();
    expectEndInView(tester, 'chat, then buttons');

    h.assistant.setHints(const <String>[]);
    await tester.pumpAndSettle();
    h.assistant.setHints(_chips);
    h.assistant.emit(_chat(17));
    await tester.pumpAndSettle();
    expectEndInView(tester, 'buttons, then chat');

    h.assistant.setHints(const <String>[]);
    await tester.pumpAndSettle();
    h.assistant.emit(_chat(20));
    await tester.pump();
    await tester.pump();
    h.assistant.setHints(_chips);
    await tester.pumpAndSettle();
    expectEndInView(tester, 'buttons a little later');
  });

  testWidgets('the keyboard never covers the last message', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    addTearDown(tester.view.resetViewInsets);
    h.assistant.emit(_chat(14));
    h.assistant.setHints(_chips);
    await tester.pumpAndSettle();
    for (final double open in <double>[60, 180, 300]) {
      tester.view.viewInsets = FakeViewPadding(bottom: open);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expectEndInView(tester, 'open');

    h.assistant.emit(_chat(16));
    await tester.pumpAndSettle();
    expectEndInView(tester, 'a new message while open');

    for (final double open in <double>[180, 60, 0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: open);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expectEndInView(tester, 'closed');
    h.assistant.emit(_chat(18));
    await tester.pumpAndSettle();
    expectEndInView(tester, 'a new message after closing');
  });

  testWidgets('sending brings a reader back to the end', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(_chat(20));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(TalkChatList), const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    if (h.assistant.sent.isEmpty) {
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pump();
    }
    h.assistant.emit(_chat(22));
    await tester.pumpAndSettle();
    expectEndInView(tester, 'after sending');
  });

  testWidgets('messages fade out under the status bar', (
    WidgetTester tester,
  ) async {
    const Key fade = ValueKey<String>('talk-status-fade');
    for (final Brightness brightness in Brightness.values) {
      await pumpTalk(
        tester,
        brightness: brightness,
        padding: const EdgeInsets.only(top: 32),
      );
      expect(tester.getRect(find.byKey(fade)).top, 0);
      expect(tester.getRect(find.byKey(fade)).height, greaterThan(32));
    }
    await pumpTalk(tester);
    expect(find.byKey(fade), findsNothing);
  });
}
