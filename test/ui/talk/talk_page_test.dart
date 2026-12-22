import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/ui/talk/talk_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'talk_harness.dart';

const UserEntry _user = UserEntry(
  id: 'u1',
  text: 'Remind me to call the dentist tomorrow at 10 am',
  marks: <TextMark>[
    TextMark(13, 30, MarkKind.title),
    TextMark(38, 48, MarkKind.time),
  ],
);

const CardEntry _asking = CardEntry(
  id: 'c1',
  kind: CardKind.task,
  state: CardState.asking,
  label: 'Should I add this?',
  title: 'Call the dentist',
  detail: 'Tomorrow, 10:00 am',
);

const CardEntry _added = CardEntry(
  id: 'c2',
  kind: CardKind.habit,
  state: CardState.added,
  label: 'Habit added',
  title: 'Read',
  detail: 'Every day, 9:00 pm',
  canUndo: true,
  canEdit: true,
);

const TextEntry _answer = TextEntry(
  id: 't1',
  text: 'Three things are still open today.',
  action: TextAction.openCamera,
);

void main() {
  testWidgets('shows bubbles, marks, cards and the thinking line', (
    WidgetTester tester,
  ) async {
    // Tall enough that the whole conversation fits, so the list does not
    // scroll the first bubble out of sight.
    final TalkHarness h = await pumpTalk(tester, size: const Size(390, 1400));
    h.assistant.emit(const <ChatEntry>[_user, _asking, _added, _answer]);
    h.assistant.setThinking(true);
    // The list scrolls to the new line after the frame, so let it settle.
    await tester.pumpAndSettle();

    expect(find.textContaining('call the dentist'), findsWidgets);
    expect(find.text('Should I add this?'), findsOneWidget);
    expect(find.text('Add it'), findsOneWidget);
    expect(find.text("Don't add"), findsOneWidget);
    expect(find.text('Habit added'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Working on it'), findsOneWidget);
    expect(find.text('Open camera'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card buttons call the assistant', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(const <ChatEntry>[_asking, _added]);
    await tester.pump();

    await tester.tap(find.text('Add it'));
    await tester.pump();
    expect(h.assistant.confirmed, <String>['c1']);

    await tester.tap(find.text("Don't add"));
    await tester.pump();
    // 'Don't add' is still offered while the card asks; the second tap hits
    // the same card again because the fake does not change state.
    expect(h.assistant.rejected, <String>['c1']);

    await tester.tap(find.text('Edit'));
    await tester.pump();
    expect(h.edits.single.id, 'c2');

    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(h.assistant.undoneCards, <String>['c2']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sends typed text and hint chips', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.setHints(const <String>["What's next?", 'Add a task']);
    await tester.pump();

    await tester.tap(find.text("What's next?"));
    await tester.pump();
    expect(h.assistant.sent, <String>["What's next?"]);

    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(h.assistant.sent.last, 'Buy milk');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('camera button hands off to the shell', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.photo_camera_outlined).first);
    await tester.pump();
    expect(h.cameras, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('listening shows bars and partial words, stop sends heard text', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    expect(h.voice.listenCount, 1);

    h.voice.emit(const VoiceLevel(0.9));
    h.voice.emit(const PartialWords('water the'));
    await tester.pump();
    expect(find.text('water the'), findsOneWidget);

    h.voice.finishHeard = 'Remind me to water the plants';
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    expect(h.voice.finishCount, 1);
    await tester.pump();
    expect(h.assistant.sent, <String>['Remind me to water the plants']);
    expect(find.text('Listening'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty heard text sends nothing', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.finishHeard = '   ';
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    await tester.pump();
    expect(h.assistant.sent, isEmpty);
    expect(find.text('Listening'), findsNothing);
  });

  testWidgets('voice problems toast their message', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(
      const VoiceProblem(VoiceProblemKind.unavailable, 'No microphone found'),
    );
    await flushTalk(tester);
    expect(find.text('No microphone found'), findsOneWidget);
    expect(find.text('Open settings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('permanentlyDenied offers a settings button', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(
      const VoiceProblem(
        VoiceProblemKind.permanentlyDenied,
        'Microphone access is off in settings',
      ),
    );
    await flushTalk(tester);
    expect(find.text('Microphone access is off in settings'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    // Tapping it is safe in tests: the plugin call is caught.
    await tester.tap(find.text('Open settings'));
    await flushTalk(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read aloud speaks only answers that arrive while open', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await envSet(h.env, SettingKeys.readAloud, true);
    h.assistant.emit(const <ChatEntry>[_answer]);
    await tester.pump();
    expect(h.voice.spoken, isEmpty);

    h.assistant.add(const TextEntry(id: 't2', text: 'A brand new answer.'));
    await tester.pump();
    expect(h.voice.spoken, <String>['A brand new answer.']);

    h.assistant.add(
      const CardEntry(
        id: 'c9',
        kind: CardKind.task,
        state: CardState.added,
        label: 'Task added',
        title: 'Water plants',
      ),
    );
    await tester.pump();
    expect(h.voice.spoken.last, contains('Water plants'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('starting to listen stops speaking', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    h.voice.spoken.add('already said');
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThanOrEqualTo(1));
  });

  testWidgets('undo answers: done fades, the rest explain why', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.undoAnswer = UndoAnswer.changedSince;
    h.assistant.emit(const <ChatEntry>[_added]);
    await tester.pump();
    await tester.tap(find.text('Undo'));
    await flushTalk(tester);
    expect(
      find.text('Something newer changed it, so it was left alone'),
      findsOneWidget,
    );

    h.assistant.undoAnswer = UndoAnswer.gone;
    await tester.tap(find.text('Undo'));
    await flushTalk(tester);
    expect(find.text('That was already taken back'), findsOneWidget);

    h.assistant.undoAnswer = UndoAnswer.done;
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(
      tester.widget<TalkCardView>(find.byType(TalkCardView)).faded,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('backgrounding stops the microphone and speaking', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('Listening'), findsNothing);
    expect(h.voice.stopSpeakingCount, greaterThanOrEqualTo(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving the page stops voice', (WidgetTester tester) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThanOrEqualTo(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('draft survives a size change', (WidgetTester tester) async {
    await pumpTalk(tester);
    await tester.enterText(find.byType(TextField), 'half-written thought');
    await tester.pump();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'half-written thought',
    );
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('talk fits 360px at 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final TalkHarness h = await pumpTalk(
        tester,
        brightness: brightness,
        scale: 2,
        size: const Size(360, 800),
      );
      h.assistant.setHints(const <String>['What is next?', 'Add a task']);
      h.assistant.emit(const <ChatEntry>[
        UserEntry(
          id: 'u9',
          text: 'मलाई कल बिहान १० बजेसम्म डाक्टरलाई फोन गर्न सम्झाउनुभयो।',
          marks: <TextMark>[TextMark(0, 10, MarkKind.title)],
        ),
        _asking,
        _added,
        TextEntry(
          id: 't9',
          text:
              'A fairly long answer that keeps going '
              'and going so the bubble has to wrap onto several lines '
              'even at twice the text size, with Devanagari: नमस्ते दुनिया.',
        ),
      ]);
      h.assistant.setThinking(true);
      await tester.pump();
      expect(find.text('Aurora'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> envSet(Env env, String key, bool value) =>
    env.settings.setBool(key, value);
