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

  testWidgets('opens with the box focused and never starts listening', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode?.hasFocus, isTrue);
    expect(h.voice.listenCount, 0);
    expect(find.text('Listening'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving from the camera puts the keyboard away', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode?.hasFocus, isTrue);

    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await tester.pump();
    expect(h.cameras, 1);
    expect(field.focusNode?.hasFocus, isFalse);

    // Coming back to the same page does not focus the box again.
    await tester.pump();
    expect(field.focusNode?.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty box shows camera and mic, text shows mic and Send', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpTalk(tester);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('Speak'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsNothing);
    expect(
      tester.getSize(find.bySemanticsLabel('Speak')).width,
      greaterThanOrEqualTo(44),
    );

    await tester.enterText(find.byType(TextField), 'buy milk');
    await tester.pump();
    expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
    expect(find.bySemanticsLabel('Speak'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);
    expect(
      tester.getSize(find.bySemanticsLabel('Speak')).width,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.bySemanticsLabel('Send')).width,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.bySemanticsLabel('Send')).height,
      greaterThanOrEqualTo(44),
    );
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the box grows to four lines and then scrolls', (
    WidgetTester tester,
  ) async {
    await pumpTalk(tester);
    final Finder field = find.byType(TextField);
    expect(tester.widget<TextField>(field).maxLines, 4);

    final double empty = tester.getSize(field).height;
    await tester.enterText(field, 'one');
    await tester.pump();
    final double one = tester.getSize(field).height;
    final double sendBottom = tester
        .getRect(find.byIcon(Icons.arrow_upward))
        .bottom;
    await tester.enterText(field, 'one\ntwo');
    await tester.pump();
    final double two = tester.getSize(field).height;
    await tester.enterText(field, 'one\ntwo\nthree');
    await tester.pump();
    final double three = tester.getSize(field).height;
    await tester.enterText(field, 'one\ntwo\nthree\nfour');
    await tester.pump();
    final double four = tester.getSize(field).height;
    await tester.enterText(field, 'one\ntwo\nthree\nfour\nfive');
    await tester.pump();
    final double five = tester.getSize(field).height;

    expect(one, greaterThanOrEqualTo(empty));
    expect(two, greaterThan(one));
    expect(three, greaterThan(two));
    expect(four, greaterThan(three));
    expect(five, closeTo(four, 0.1));
    expect(
      tester.getRect(find.byIcon(Icons.arrow_upward)).bottom,
      closeTo(sendBottom, 0.1),
      reason: 'buttons stay at the bottom when the box grows',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('partial words fill the box and typing stops listening', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.enterText(find.byType(TextField), 'buy milk');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(h.voice.listenCount, 1);
    expect(find.text('Listening'), findsOneWidget);

    h.voice.emit(const VoiceLevel(0.9));
    h.voice.emit(const PartialWords('and soap'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'buy milk and soap',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.selection,
      const TextSelection.collapsed(offset: 'buy milk and soap'.length),
    );

    // Typing stops the microphone and keeps exactly the typed words.
    await tester.enterText(
      find.byType(TextField),
      'buy milk and soap and bread',
    );
    await tester.pump();
    expect(find.text('Listening'), findsNothing);
    expect(find.bySemanticsLabel('Stop listening'), findsNothing);

    // A late event from the old listen must not overwrite the typed text.
    h.voice.emit(const PartialWords('late words'));
    h.voice.emitHeard('late final words');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'buy milk and soap and bread',
    );
    expect(find.text('Listening'), findsNothing);
    expect(h.assistant.sent, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long spoken words keep the end of the box in view', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(PartialWords(List<String>.filled(40, 'word').join(' ')));
    await tester.pump();
    await tester.pump();
    final ScrollController scroll = tester
        .widget<TextField>(find.byType(TextField))
        .scrollController!;
    expect(scroll.hasClients, isTrue);
    expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('stop replaces partials with final words and waits to send', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(const PartialWords('water the'));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    expect(find.bySemanticsLabel('Stop listening'), findsOneWidget);

    h.voice.finishHeard = 'Remind me to water the plants';
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    await tester.pump();

    expect(h.voice.finishCount, 1);
    expect(h.assistant.sent, isEmpty);
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'Remind me to water the plants');
    expect(
      field.controller?.selection,
      const TextSelection.collapsed(
        offset: 'Remind me to water the plants'.length,
      ),
    );
    expect(field.focusNode?.hasFocus, isTrue);
    expect(find.text('Check the words, then send.'), findsOneWidget);
    expect(find.text('Listening'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pump();
    expect(h.assistant.sendCalls, hasLength(1));
    expect(h.assistant.sendCalls.single.text, 'Remind me to water the plants');
    expect(h.assistant.sendCalls.single.heard, isTrue);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pause ends listening the same way as Stop', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(const PartialWords('water the'));
    await tester.pump();
    h.voice.emitHeard('water the plants');
    await tester.pump();

    expect(find.text('Listening'), findsNothing);
    expect(h.assistant.sent, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'water the plants',
    );
    expect(find.text('Check the words, then send.'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'typed text before speaking counts as heard, clearing resets it',
    (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final TalkHarness h = await pumpTalk(tester);
      await tester.enterText(find.byType(TextField), 'buy milk');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.mic_none));
      await tester.pump();
      h.voice.emitHeard('and eggs');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'buy milk and eggs',
      );
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pump();
      expect(h.assistant.sendCalls.single.heard, isTrue);

      // Clearing the box loses the heard mark for the next text.
      await tester.tap(find.byIcon(Icons.mic_none));
      await tester.pump();
      h.voice.emitHeard('water the plants');
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'water the plants');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pump();
      expect(h.assistant.sendCalls.last.heard, isFalse);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('send after speaking on sends at once with heard true', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await envSet(h.env, SettingKeys.sendAfterSpeaking, true);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(const PartialWords('water the'));
    await tester.pump();
    h.voice.finishHeard = 'water the plants';
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    await tester.pump();

    expect(h.assistant.sendCalls, hasLength(1));
    expect(h.assistant.sendCalls.single.text, 'water the plants');
    expect(h.assistant.sendCalls.single.heard, isTrue);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing heard shows the missed line until typing', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.enterText(find.byType(TextField), 'buy milk');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.finishHeard = '   ';
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    await tester.pump();

    expect(h.assistant.sent, isEmpty);
    expect(find.text('Listening'), findsNothing);
    expect(
      find.text("I didn't catch that. Try again, or type it."),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'buy milk',
    );

    await tester.enterText(find.byType(TextField), 'buy milk now');
    await tester.pump();
    expect(
      find.text("I didn't catch that. Try again, or type it."),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bars show with the word Listening in reduced motion', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester, reduceMotion: true);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    expect(find.byType(TalkWaveBars), findsOneWidget);
    expect(find.bySemanticsLabel(kTalkStopLabel), findsOneWidget);
    h.voice.emit(const VoiceLevel(0.6));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TalkWaveBars), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a service with no partial words fills the box at the end', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    expect(find.byType(TalkWaveBars), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    h.voice.emitHeard('call mum tomorrow');
    await tester.pump();
    expect(find.text('Listening'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'call mum tomorrow',
    );
    expect(find.text('Check the words, then send.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read aloud never speaks while listening', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await h.env.settings.setString(SettingKeys.readAloudWhen, 'always');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't9', text: 'A new answer.'));
    await tester.pump();
    expect(h.voice.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a microphone problem keeps the words already in the box', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.enterText(find.byType(TextField), 'buy milk');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(const PartialWords('and eggs'));
    await tester.pump();
    h.voice.emit(
      const VoiceProblem(VoiceProblemKind.unavailable, 'No microphone found'),
    );
    await flushTalk(tester);

    expect(find.text('No microphone found'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'buy milk and eggs',
    );
    expect(find.text('Listening'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard action sends what is in the box', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.showKeyboard(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'buy milk');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(h.assistant.sent, <String>['buy milk']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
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
    await h.env.settings.setString(SettingKeys.readAloudWhen, 'always');
    await tester.pump();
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

  testWidgets('backgrounding stops the microphone and keeps heard words', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    h.voice.emit(const PartialWords('water the'));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('Listening'), findsNothing);
    expect(h.voice.stopSpeakingCount, greaterThanOrEqualTo(1));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'water the',
    );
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

  testWidgets('draft survives rotation and the keyboard opening', (
    WidgetTester tester,
  ) async {
    await pumpTalk(tester);
    await tester.enterText(find.byType(TextField), 'half-written thought');
    await tester.pump();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'half-written thought',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'half-written thought',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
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
