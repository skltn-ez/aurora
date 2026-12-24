/// Every Talk state with real-looking long data, at the two phone sizes the
/// brief names, both text scales and both themes.
///
/// A failure here is an overflow, an exception, or a control that left the
/// screen: the text field and Send button stay reachable, cards keep Undo and
/// the fix button on screen, the listening bar keeps its stop button, and an
/// error toast keeps its action.
library;

import 'dart:io';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/ui/talk/talk_fix.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/reachable_buttons.dart';
import 'talk_harness.dart';

/// Sizes the brief names.
const List<Size> _sizes = <Size>[Size(360, 740), Size(411, 890)];

/// Text scales the brief names.
const List<double> _scales = <double>[1.0, 2.0];

/// Five long words, for names on cards.
const String _fiveWords =
    'encyclopedia particularly extraordinarily unimaginable communication';

/// The states the brief names.
enum _State {
  empty,
  longChat,
  taskCard,
  habitCard,
  moneyCard,
  listening,
  error,
}

/// One 60-letter word.
final String _word60 = List<String>.filled(60, 'm').join();

/// One 400-letter message: a paragraph with no spaces at all.
final String _letters400 = List<String>.filled(400, 'w').join();

/// An answer that lands on several lines.
const String _severalLines =
    'Three things are still open today. '
    'You have a dentist appointment at 10:00 am, '
    'the invoices are due before lunch, '
    'and the water bill is still unpaid. '
    'Would you like me to move the invoices to the afternoon?';

/// The main button each state must keep on screen, if it has one.
String? _buttonFor(_State state) => switch (state) {
  _State.taskCard => 'Undo',
  _State.habitCard => 'Undo',
  _State.moneyCard => 'Undo',
  _State.error => 'Open settings',
  _State.empty || _State.longChat || _State.listening => null,
};

/// States that carry a card made from a heard message, so the "Fix what I
/// heard" button is on screen too.
bool _showsFixButton(_State state) =>
    state == _State.taskCard ||
    state == _State.habitCard ||
    state == _State.moneyCard;

void main() {
  // The real font, like the today and habits fit tests.
  setUpAll(() async {
    final Uint8List bytes = File('assets/fonts/AlbertSans.ttf')
        .readAsBytesSync();
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  });

  /// Puts the page into [state].
  Future<void> apply(WidgetTester tester, TalkHarness h, _State state) async {
    switch (state) {
      case _State.empty:
        break;
      case _State.longChat:
        h.assistant.emit(<ChatEntry>[
          UserEntry(
            id: 'u-long',
            text: '$_letters400 $_word60',
            marks: <TextMark>[TextMark(0, _letters400.length, MarkKind.title)],
            canFix: true,
          ),
          const TextEntry(id: 't-long', text: _severalLines),
        ]);
      case _State.taskCard:
        h.assistant.emit(<ChatEntry>[
          UserEntry(
            id: 'u-task',
            text: 'Remind me to $_fiveWords tomorrow',
            canFix: true,
          ),
          const CardEntry(
            id: 'c-task',
            kind: CardKind.task,
            state: CardState.added,
            label: 'Task added',
            title: _fiveWords,
            detail: 'Tomorrow, 1:00 pm, repeating every day',
            canUndo: true,
            canEdit: true,
          ),
        ]);
      case _State.habitCard:
        h.assistant.emit(<ChatEntry>[
          UserEntry(
            id: 'u-habit',
            text: 'Start a habit to $_fiveWords every evening',
            canFix: true,
          ),
          const CardEntry(
            id: 'c-habit',
            kind: CardKind.habit,
            state: CardState.added,
            label: 'Habit added',
            title: _fiveWords,
            detail: 'Every day, 9:00 pm, 8 glasses',
            canUndo: true,
            canEdit: true,
          ),
        ]);
      case _State.moneyCard:
        h.assistant.emit(<ChatEntry>[
          UserEntry(
            id: 'u-money',
            text: 'I spent Rs 1,450 on $_fiveWords',
            canFix: true,
          ),
          const CardEntry(
            id: 'c-money',
            kind: CardKind.money,
            state: CardState.added,
            label: 'Money added',
            title: _fiveWords,
            detail: 'Rs 1,450, Eating out',
            canUndo: true,
            canEdit: true,
          ),
        ]);
      case _State.listening:
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        h.voice.emit(const VoiceLevel(0.9));
        h.voice.emit(PartialWords('water the $_word60'));
        await tester.pump();
        return;
      case _State.error:
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        h.voice.emit(
          const VoiceProblem(
            VoiceProblemKind.permanentlyDenied,
            'Microphone access is off in settings, so Aurora cannot hear you '
            'until you turn it back on.',
          ),
        );
        await flushTalk(tester);
        return;
    }
    await tester.pumpAndSettle();
  }

  /// Fails unless [finder] sits fully inside [size].
  void expectInside(
    WidgetTester tester,
    Finder finder,
    Size size,
    String what,
  ) {
    expect(finder, findsWidgets, reason: '$what must be on screen');
    final Rect rect = tester.getRect(finder.first);
    expect(
      rect.left,
      greaterThanOrEqualTo(-0.5),
      reason: '$what left the screen on the left',
    );
    expect(
      rect.right,
      lessThanOrEqualTo(size.width + 0.5),
      reason: '$what left the screen on the right',
    );
    expect(
      rect.top,
      greaterThanOrEqualTo(-0.5),
      reason: '$what left the screen at the top',
    );
    expect(
      rect.bottom,
      lessThanOrEqualTo(size.height + 0.5),
      reason: '$what left the screen at the bottom',
    );
  }

  for (final Size size in _sizes) {
    for (final Brightness brightness in Brightness.values) {
      for (final double scale in _scales) {
        final String label =
            '${size.width.round()}x${size.height.round()} '
            '${brightness.name} ${scale}x';

        for (final _State state in _State.values) {
          testWidgets('talk ${state.name} fits, $label', (
            WidgetTester tester,
          ) async {
            // The stop and send buttons are found by their screen-reader
            // labels, which needs the semantics tree turned on.
            final SemanticsHandle semantics = tester.ensureSemantics();
            final TalkHarness h = await pumpTalk(
              tester,
              brightness: brightness,
              scale: scale,
              size: size,
            );
            await apply(tester, h, state);
            expect(
              tester.takeException(),
              isNull,
              reason: 'talk ${state.name} must not overflow at $label',
            );

            if (state == _State.listening) {
              // The box stays while listening, and the stop button is the
              // control that must stay reachable.
              expectInside(
                tester,
                find.bySemanticsLabel('Stop listening'),
                size,
                'stop button',
              );
            } else {
              expectInside(tester, find.byType(TextField), size, 'text field');
              // A draft turns Speak into Send; both live in the same spot.
              await tester.enterText(find.byType(TextField), 'Buy milk');
              await tester.pump();
              expectInside(
                tester,
                find.bySemanticsLabel('Send'),
                size,
                'send button',
              );
            }

            final String? button = _buttonFor(state);
            if (button != null) {
              expectInside(tester, find.text(button), size, button);
            }
            if (_showsFixButton(state)) {
              // With big text the message is scrolled up behind its card.
              await tester.dragUntilVisible(
                find.text(kTalkFixLabel),
                find.byType(ListView).first,
                const Offset(0, 80),
              );
              await tester.pumpAndSettle();
              expectInside(
                tester,
                find.text(kTalkFixLabel),
                size,
                'fix what I heard',
              );
            }

            expect(
              tester.takeException(),
              isNull,
              reason: 'talk ${state.name} must not overflow at $label',
            );
            expectReachableButtons(tester, 'talk ${state.name}');
            semantics.dispose();
          });
        }
      }
    }
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('talk with the keyboard open fits 360 wide at 200% in '
        '${brightness.name}', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      const double keyboard = 260;
      const Size size = Size(360, 800);
      const double bottom = 800 - keyboard + 0.5;
      final TalkHarness h = await pumpTalk(
        tester,
        brightness: brightness,
        scale: 2,
        size: size,
        keyboard: keyboard,
      );
      await tester.enterText(
        find.byType(TextField),
        'one\ntwo\nthree\nfour\nfive',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.mic_none));
      await tester.pump();
      h.voice.emit(const PartialWords('and more words'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(bottom),
      );
      expect(
        tester.getRect(find.bySemanticsLabel('Stop listening')).bottom,
        lessThanOrEqualTo(bottom),
      );
      expect(
        tester.getRect(find.text('Listening')).bottom,
        lessThanOrEqualTo(bottom),
      );

      h.voice.finishHeard = 'one two three four five and more words';
      await tester.tap(find.bySemanticsLabel('Stop listening'));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Check the words, then send.'), findsOneWidget);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(bottom),
      );
      expect(
        tester.getRect(find.bySemanticsLabel('Send')).bottom,
        lessThanOrEqualTo(bottom),
      );
      expect(
        tester.getRect(find.text('Check the words, then send.')).bottom,
        lessThanOrEqualTo(bottom),
      );
      semantics.dispose();
    });

    testWidgets(
      'talk missed line with the keyboard open fits 360 wide at 200% in '
      '${brightness.name}',
      (WidgetTester tester) async {
        const double keyboard = 260;
        const Size size = Size(360, 800);
        const double bottom = 800 - keyboard + 0.5;
        await pumpTalk(
          tester,
          brightness: brightness,
          scale: 2,
          size: size,
          keyboard: keyboard,
        );
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Stop listening'));
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .getRect(find.text("I didn't catch that. Try again, or type it."))
              .bottom,
          lessThanOrEqualTo(bottom),
        );
        expect(
          tester.getRect(find.byType(TextField)).bottom,
          lessThanOrEqualTo(bottom),
        );
      },
    );
  }
}
