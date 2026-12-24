import 'dart:async';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/ui/talk/talk_fix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'talk_harness.dart';

const UserEntry _heard = UserEntry(
  id: 'u-heard',
  text: 'water the plants',
  heard: true,
  canFix: true,
);

const UserEntry _heard2 = UserEntry(
  id: 'u-heard-2',
  text: 'call mum tomorrow',
  heard: true,
  canFix: true,
);

const CardEntry _asking = CardEntry(
  id: 'c1',
  kind: CardKind.task,
  state: CardState.asking,
  label: 'Should I add this?',
  title: 'Water the plants',
  detail: 'Today',
);

const TextEntry _answer = TextEntry(id: 'a1', text: 'Done.');

Future<void> _openFix(WidgetTester tester, TalkHarness h) async {
  h.assistant.emit(const <ChatEntry>[_heard, _answer]);
  await tester.pump();
  await tester.tap(find.text(kTalkFixLabel));
  await tester.pump();
}

void main() {
  group('Fix what I heard', () {
    testWidgets('spoken sends heard true, typed and chip send without heard', (
      WidgetTester tester,
    ) async {
      final TalkHarness h = await pumpTalk(tester);
      h.assistant.setHints(const <String>['Add a task']);
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'Buy milk');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();

      await tester.tap(find.text('Add a task'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.mic_none));
      await tester.pump();
      h.voice.finishHeard = 'hello there';
      await tester.tap(find.bySemanticsLabel('Stop listening'));
      await tester.pump();
      await tester.pump();
      expect(h.assistant.sendCalls, hasLength(2));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'hello there',
      );
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();

      expect(h.assistant.sendCalls[0].text, 'Buy milk');
      expect(h.assistant.sendCalls[0].heard, isFalse);
      expect(h.assistant.sendCalls[0].replaces, isNull);
      expect(h.assistant.sendCalls[1].text, 'Add a task');
      expect(h.assistant.sendCalls[1].heard, isFalse);
      expect(h.assistant.sendCalls[2].text, 'hello there');
      expect(h.assistant.sendCalls[2].heard, isTrue);
      expect(h.assistant.sendCalls[2].replaces, isNull);
    });

    testWidgets(
      'shows fix button for canFix heard message, hidden while thinking, '
      'also present with asking card',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        h.assistant.emit(const <ChatEntry>[_heard, _asking]);
        await tester.pump();

        expect(find.text(kTalkFixLabel), findsOneWidget);

        // Right aligned and 48px tap target.
        final Align align = tester.widget<Align>(
          find
              .ancestor(
                of: find.text(kTalkFixLabel),
                matching: find.byType(Align),
              )
              .first,
        );
        expect(align.alignment, Alignment.centerRight);
        final Size size = tester.getSize(find.byType(TalkFixButton));
        expect(size.height, greaterThanOrEqualTo(48));

        // Hidden while an answer is on its way.
        h.assistant.setThinking(true);
        await tester.pump();
        expect(find.text(kTalkFixLabel), findsNothing);
        expect(find.text(kTalkFixingLabel), findsNothing);

        h.assistant.setThinking(false);
        await tester.pump();
        expect(find.text(kTalkFixLabel), findsOneWidget);
      },
    );

    testWidgets(
      'tap enters fix mode: keeps draft, fills heard words, focuses end, '
      'shows fixing pressed, shows fix row and hides chips; empty draft shows '
      'other hint and mic',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        h.assistant.setHints(const <String>['What is next?']);
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'my draft');
        await tester.pump();
        await _openFix(tester, h);

        // Chat unchanged.
        expect(find.text('water the plants'), findsNWidgets(2));
        expect(find.text('Done.'), findsOneWidget);

        // Field has heard words, cursor at end, focused.
        final TextField field = tester.widget<TextField>(
          find.byType(TextField),
        );
        expect(field.controller?.text, 'water the plants');
        expect(
          field.controller?.selection,
          const TextSelection.collapsed(offset: 'water the plants'.length),
        );
        expect(field.focusNode?.hasFocus, isTrue);

        // Button shows Fixing below and is pressed for screen readers.
        expect(find.text(kTalkFixingLabel), findsOneWidget);
        expect(find.text(kTalkFixLabel), findsNothing);
        expect(
          tester.getSemantics(find.bySemanticsLabel(kTalkFixingLabel)),
          matchesSemantics(
            label: kTalkFixingLabel,
            isButton: true,
            hasToggledState: true,
            isToggled: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );

        // Fix row shown, chips hidden.
        expect(find.text(kTalkFixHintChange), findsOneWidget);
        expect(find.text(kTalkFixCancel), findsOneWidget);
        expect(find.text('What is next?'), findsNothing);

        // Empty draft => other hint and mic.
        await tester.enterText(find.byType(TextField), '');
        await tester.pump();
        expect(find.text(kTalkFixHintEmpty), findsOneWidget);
        expect(find.text(kTalkFixHintChange), findsNothing);
        expect(find.byIcon(Icons.mic_none), findsOneWidget);
      },
    );

    testWidgets(
      'send while fixing calls send with replaces and heard true, ends fixing '
      'and restores kept draft; old message stays until new answer arrives',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        h.assistant.sendBlock = Completer<void>();
        await tester.enterText(find.byType(TextField), 'my draft');
        await tester.pump();
        await _openFix(tester, h);

        // Edit and send.
        await tester.enterText(find.byType(TextField), 'water the roses');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();

        // Fixing ended, kept draft restored.
        expect(find.text(kTalkFixingLabel), findsNothing);
        expect(find.text(kTalkFixHintChange), findsNothing);
        final TextField field = tester.widget<TextField>(
          find.byType(TextField),
        );
        expect(field.controller?.text, 'my draft');

        // Send called with replaces and heard.
        expect(h.assistant.sendCalls, hasLength(1));
        expect(h.assistant.sendCalls.single.text, 'water the roses');
        expect(h.assistant.sendCalls.single.heard, isTrue);
        expect(h.assistant.sendCalls.single.replaces, 'u-heard');

        // Old message and answer still on screen (engine hasn't emitted new).
        expect(find.text('water the plants'), findsOneWidget);
        expect(find.text('Done.'), findsOneWidget);

        // Release send and let engine emit new answer.
        h.assistant.sendBlock!.complete();
        await tester.pump();
        h.assistant.emit(const <ChatEntry>[
          UserEntry(
            id: 'u-heard',
            text: 'water the roses',
            heard: true,
            canFix: true,
          ),
          TextEntry(id: 'a2', text: 'Updated.'),
        ]);
        await tester.pump();
        expect(find.text('water the roses'), findsWidgets);
        expect(find.text('Updated.'), findsOneWidget);
      },
    );

    testWidgets(
      'kept result with different words shows toast; same words ends fixing '
      'with no send and no toast; stopped does nothing',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        h.assistant.sendOutcome = SendOutcome.kept;
        await _openFix(tester, h);

        // Different words -> send, kept toast.
        await tester.enterText(find.byType(TextField), 'water the roses');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(h.assistant.sendCalls, hasLength(1));
        expect(find.text(kTalkFixKeptToast), findsOneWidget);

        // Dismiss toast before next case.
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();

        // Same words -> no send, no toast.
        h.assistant.sendCalls.clear();
        h.assistant.sent.clear();
        await _openFix(tester, h);
        // draft already contains the heard words (same as original)
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();
        expect(h.assistant.sendCalls, isEmpty);
        expect(find.text(kTalkFixKeptToast), findsNothing);
        expect(find.text(kTalkFixingLabel), findsNothing);

        // Stopped -> nothing.
        h.assistant.sendOutcome = SendOutcome.stopped;
        await tester.tap(find.text(kTalkFixLabel));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'changed');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(h.assistant.sendCalls, hasLength(1));
        expect(find.text(kTalkFixKeptToast), findsNothing);
      },
    );

    testWidgets(
      'cancel restores kept draft; tapping fix on another message moves there '
      'and keeps first draft; disappearing or losing canFix ends like cancel',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        h.assistant.setHints(const <String>['Hint chip']);
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'my draft');
        await tester.pump();
        h.assistant.emit(const <ChatEntry>[_heard, _heard2, _answer]);
        await tester.pump();

        // Fix first.
        await tester.tap(find.text(kTalkFixLabel).first);
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'water the plants',
        );

        // Move to second message - keeps first draft.
        await tester.tap(find.text(kTalkFixLabel).last);
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'call mum tomorrow',
        );
        expect(find.text(kTalkFixingLabel), findsOneWidget);

        // Cancel restores original kept draft.
        await tester.tap(find.text(kTalkFixCancel));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'my draft',
        );
        expect(find.text(kTalkFixingLabel), findsNothing);
        expect(find.text('Hint chip'), findsOneWidget);

        // Fix again, then message loses canFix -> ends like cancel.
        await tester.enterText(find.byType(TextField), 'draft 2');
        await tester.pump();
        await tester.tap(find.text(kTalkFixLabel).first);
        await tester.pump();
        expect(find.text(kTalkFixingLabel), findsOneWidget);
        h.assistant.emit(const <ChatEntry>[
          UserEntry(
            id: 'u-heard',
            text: 'water the plants',
            heard: true,
            canFix: false,
          ),
          _heard2,
          _answer,
        ]);
        await tester.pump();
        expect(find.text(kTalkFixingLabel), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'draft 2',
        );

        // Fix again, then message disappears -> ends like cancel.
        await tester.tap(
          find.text(kTalkFixLabel),
        ); // only heard2 remains fixable
        await tester.pump();
        expect(find.text(kTalkFixingLabel), findsOneWidget);
        h.assistant.emit(const <ChatEntry>[_answer]);
        await tester.pump();
        expect(find.text(kTalkFixingLabel), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'draft 2',
        );
      },
    );

    testWidgets(
      'speaking while fixing sends with replaces and heard true; empty or '
      'failed listen leaves fixing on with field as it was',
      (WidgetTester tester) async {
        final TalkHarness h = await pumpTalk(tester);
        await _openFix(tester, h);

        // Empty listen leaves fixing on.
        await tester.enterText(find.byType(TextField), '');
        await tester.pump(); // show mic
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        h.voice.finishHeard = '   ';
        await tester.tap(find.bySemanticsLabel('Stop listening'));
        await tester.pump();
        await tester.pump();
        expect(h.assistant.sendCalls, isEmpty);
        expect(find.text(kTalkFixingLabel), findsOneWidget);
        expect(find.text(kTalkFixHintEmpty), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '',
        );

        // Failed listen leaves fixing on.
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        h.voice.emit(
          const VoiceProblem(VoiceProblemKind.unavailable, 'No mic'),
        );
        await flushTalk(tester);
        expect(find.text(kTalkFixingLabel), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '',
        );

        // Successful speak while fixing replaces the words in the box.
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        h.voice.emit(const PartialWords('water the'));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'water the',
        );
        h.voice.finishHeard = 'water the roses';
        await tester.tap(find.bySemanticsLabel('Stop listening'));
        await tester.pump();
        await tester.pump();
        expect(h.assistant.sendCalls, isEmpty);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'water the roses',
        );
        expect(find.text(kTalkFixingLabel), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump();
        expect(h.assistant.sendCalls, hasLength(1));
        expect(h.assistant.sendCalls.single.text, 'water the roses');
        expect(h.assistant.sendCalls.single.heard, isTrue);
        expect(h.assistant.sendCalls.single.replaces, 'u-heard');
        expect(find.text(kTalkFixingLabel), findsNothing);

        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('Cancel while speaking sends nothing', (tester) async {
    final TalkHarness h = await pumpTalk(tester);
    await _openFix(tester, h);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    await tester.tap(find.text(kTalkFixCancel));
    await tester.pump();
    h.voice.emitHeard('water the plans');
    await tester.pump();
    expect(h.assistant.sent, isEmpty);
    expect(find.text(kTalkFixLabel), findsOneWidget);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('fix UI fits 360px at 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final TalkHarness h = await pumpTalk(
        tester,
        brightness: brightness,
        scale: 2,
        size: const Size(360, 800),
      );
      h.assistant.emit(const <ChatEntry>[
        UserEntry(
          id: 'u-long',
          text: 'मलाई कल बिहान १० बजेसम्म डाक्टरलाई फोन गर्न सम्झाउनुभयो।',
          heard: true,
          canFix: true,
        ),
        _answer,
      ]);
      await tester.pump();

      final Finder fix = find.text(kTalkFixLabel);
      await tester.ensureVisible(fix);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(fix);
      await tester.pump();
      expect(find.text(kTalkFixingLabel), findsOneWidget);
      expect(find.text(kTalkFixHintChange), findsOneWidget);
      expect(find.text(kTalkFixCancel), findsOneWidget);

      // Ensure controls are still tappable / no overflow.
      await tester.ensureVisible(find.text(kTalkFixCancel));
      final Size cancelSize = tester.getSize(find.text(kTalkFixCancel));
      expect(cancelSize.height, greaterThanOrEqualTo(20));
      expect(tester.takeException(), isNull);
    });
  }
}
