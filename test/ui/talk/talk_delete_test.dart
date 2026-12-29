import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'talk_harness.dart';

const List<ChatEntry> _chat = <ChatEntry>[
  UserEntry(id: 'u1', text: 'Remind me to call Deepa', heard: true),
  CardEntry(
    id: 'c1',
    kind: CardKind.task,
    state: CardState.added,
    label: 'Reminder set',
    title: 'Call Deepa',
    detail: 'Tomorrow, 10:00 am',
    canUndo: true,
    canEdit: true,
  ),
  TextEntry(id: 't1', text: 'Nothing else is open today.'),
];

const List<ChatEntry> _more = <ChatEntry>[
  CardEntry(
    id: 'c2',
    kind: CardKind.money,
    state: CardState.asking,
    label: 'Should I add this?',
    title: 'Lunch',
    detail: 'Rs 450, Eating out',
  ),
  CardEntry(
    id: 'c3',
    kind: CardKind.task,
    state: CardState.added,
    label: 'Timer started',
    title: 'Tea',
    isTimer: true,
  ),
];

void main() {
  Future<TalkHarness> pump(
    WidgetTester tester, {
    double scale = 1,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
  }) async {
    final TalkHarness h = await pumpTalk(
      tester,
      scale: scale,
      size: size,
      brightness: brightness,
    );
    h.assistant.emit(_chat);
    await tester.pumpAndSettle();
    return h;
  }

  Finder start() => find.bySemanticsLabel('Delete messages');
  Finder delete() => find.bySemanticsLabel('Delete selected messages');

  testWidgets('an empty conversation offers nothing to delete', (
    WidgetTester tester,
  ) async {
    await pumpTalk(tester);
    expect(start(), findsNothing);
  });

  testWidgets('hold one message, delete it, and undo', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pump(tester);
    await tester.longPress(find.text('Nothing else is open today.'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(delete());
    await flushTalk(tester);
    expect(h.assistant.deletes, <Set<String>?>[
      <String>{'t1'},
    ]);
    expect(find.text('Message deleted'), findsOneWidget);
    expect(find.text('Nothing else is open today.'), findsNothing);
    expect(find.text('1 selected'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(AuroraToast),
        matching: find.text('Undo'),
      ),
    );
    await flushTalk(tester);
    expect(find.text('Nothing else is open today.'), findsOneWidget);
  });

  testWidgets('taps pick messages and never press their buttons', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pump(tester);
    await tester.tap(start());
    await tester.pumpAndSettle();
    expect(find.text('Select messages'), findsOneWidget);

    await tester.tap(delete());
    await tester.pumpAndSettle();
    expect(h.assistant.deletes, isEmpty);

    await tester.tap(find.text('Undo'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(h.assistant.undoneCards, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('Call Deepa'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Select messages'), findsOneWidget);
  });

  testWidgets('All deletes the whole conversation and says what stays', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pump(tester);
    await tester.tap(start());
    await tester.pumpAndSettle();
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.tap(delete());
    await flushTalk(tester);
    expect(h.assistant.deletes, <Set<String>?>[null]);
    expect(
      find.text('3 messages deleted. What was added stays.'),
      findsOneWidget,
    );
  });

  testWidgets('back leaves the picking before the page', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    await tester.tap(start());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Select messages'), findsNothing);
    expect(find.text('Nothing else is open today.'), findsOneWidget);
  });

  testWidgets('screen readers hear each message as a check box', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester);
    await tester.tap(start());
    await tester.pumpAndSettle();
    final Finder row = find.bySemanticsLabel('Nothing else is open today.');
    expect(
      tester.getSemantics(row),
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    handle.dispose();
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('fits a small phone with large text, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final TalkHarness h = await pump(
        tester,
        scale: 2,
        size: const Size(320, 1600),
        brightness: brightness,
      );
      expect(tester.takeException(), isNull);
      for (final ChatEntry entry in _more) {
        h.assistant.add(entry);
      }
      await tester.pumpAndSettle();
      await tester.tap(start());
      await tester.pumpAndSettle();
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
