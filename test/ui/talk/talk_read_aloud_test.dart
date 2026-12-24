import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'talk_harness.dart';

final class _FakeRinger implements RingerModeReader {
  _FakeRinger(this.mode);

  RingerMode mode;

  @override
  Future<RingerMode> read() async => mode;
}

const UserEntry _typing = UserEntry(id: 'u1', text: 'Remind me to shower');
const UserEntry _heard = UserEntry(
  id: 'u1',
  text: 'Remind me to shower',
  heard: true,
);

Future<void> _setWhen(TalkHarness h, String value) async {
  await h.env.settings.setString(SettingKeys.readAloudWhen, value);
}

Future<void> _pumpRead(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('by default only answers to a heard message are read', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.assistant.emit(const <ChatEntry>[_heard]);
    await tester.pump();

    h.assistant.add(const TextEntry(id: 't1', text: 'A brand new answer.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, <String>['A brand new answer.']);

    h.voice.spoken.clear();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't2', text: 'Typed answer.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('always reads typed answers and never reads when set to never', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'Typed answer.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, <String>['Typed answer.']);

    h.voice.spoken.clear();
    await _setWhen(h, 'never');
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't2', text: 'Another answer.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'several answers for one message are read in order, one at a time',
    (WidgetTester tester) async {
      final TalkHarness h = await pumpTalk(tester);
      h.voice.holdSpeak = true;
      h.assistant.emit(const <ChatEntry>[_heard]);
      await tester.pump();

      h.assistant.emit(const <ChatEntry>[
        _heard,
        TextEntry(id: 't1', text: 'First answer.'),
        CardEntry(
          id: 'c1',
          kind: CardKind.task,
          state: CardState.added,
          label: 'Reminder set',
          title: 'Take a shower',
          detail: 'Tomorrow, 2:00 pm',
        ),
      ]);
      await _pumpRead(tester);
      expect(h.voice.spoken, <String>['First answer.']);

      h.voice.finishSpeak();
      await _pumpRead(tester);
      expect(h.voice.spoken, <String>[
        'First answer.',
        'Reminder set, Take a shower, tomorrow at 2 pm.',
      ]);

      h.voice.finishSpeak();
      await _pumpRead(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an answer that arrives after back is not read', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'Too late.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an answer that arrives while the app is paused is not read', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'In the background.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('silent and vibrate phones read nothing', (
    WidgetTester tester,
  ) async {
    for (final RingerMode mode in const <RingerMode>[
      RingerMode.silent,
      RingerMode.vibrate,
    ]) {
      final _FakeRinger ringer = _FakeRinger(mode);
      final TalkHarness h = await pumpTalk(tester, ringer: ringer);
      await _setWhen(h, 'always');
      await tester.pump();
      h.assistant.emit(const <ChatEntry>[_typing]);
      await tester.pump();
      h.assistant.add(TextEntry(id: 't1', text: 'Quiet please ${mode.name}.'));
      await _pumpRead(tester);
      expect(h.voice.spoken, isEmpty, reason: mode.name);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a failed ringer read counts as not silent', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(
      tester,
      ringer: _FakeRinger(RingerMode.unknown),
    );
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'Read it.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, <String>['Read it.']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader on keeps Aurora quiet', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester, screenReader: true);
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'Not twice.'));
    await _pumpRead(tester);
    expect(h.voice.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the header speaker button stops reading and drops the queue', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.voice.holdSpeak = true;
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[
      _typing,
      TextEntry(id: 't1', text: 'First answer.'),
      TextEntry(id: 't2', text: 'Second answer.'),
    ]);
    await _pumpRead(tester);
    expect(find.bySemanticsLabel('Stop reading'), findsOneWidget);
    expect(h.voice.spoken, <String>['First answer.']);

    await tester.tap(find.bySemanticsLabel('Stop reading'));
    await _pumpRead(tester);
    expect(find.bySemanticsLabel('Stop reading'), findsNothing);
    expect(h.voice.stopSpeakingCount, greaterThan(0));
    expect(h.voice.spoken, <String>['First answer.']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing, sending, mic, camera and card buttons stop reading', (
    WidgetTester tester,
  ) async {
    Future<TalkHarness> started() async {
      final TalkHarness h = await pumpTalk(tester);
      h.voice.holdSpeak = true;
      await _setWhen(h, 'always');
      await tester.pump();
      h.assistant.emit(const <ChatEntry>[_typing]);
      await tester.pump();
      h.assistant.add(const TextEntry(id: 't1', text: 'Reading now.'));
      await _pumpRead(tester);
      expect(h.voice.spoken, <String>['Reading now.']);
      return h;
    }

    // Typing.
    TalkHarness h = await started();
    int before = h.voice.stopSpeakingCount;
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThan(before));
    expect(find.bySemanticsLabel('Stop reading'), findsNothing);
    h.voice.finishAllSpeak();

    // Sending with a hint chip.
    h = await started();
    h.assistant.setHints(const <String>['Next?']);
    await tester.pump();
    before = h.voice.stopSpeakingCount;
    await tester.tap(find.text('Next?'));
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThan(before));
    h.voice.finishAllSpeak();

    // Card buttons.
    h = await started();
    h.assistant.add(
      const CardEntry(
        id: 'c1',
        kind: CardKind.task,
        state: CardState.asking,
        label: 'Should I add this?',
        title: 'Call the dentist',
      ),
    );
    await _pumpRead(tester);
    before = h.voice.stopSpeakingCount;
    await tester.tap(find.text('Add it'));
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThan(before));
    h.voice.finishAllSpeak();

    // Camera.
    h = await started();
    before = h.voice.stopSpeakingCount;
    await tester.tap(find.byIcon(Icons.photo_camera_outlined).first);
    await tester.pump();
    expect(h.voice.stopSpeakingCount, greaterThan(before));
    h.voice.finishAllSpeak();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the microphone opens only after speaking has stopped', (
    WidgetTester tester,
  ) async {
    final TalkHarness h = await pumpTalk(tester);
    h.voice.holdSpeak = true;
    await _setWhen(h, 'always');
    await tester.pump();
    h.assistant.emit(const <ChatEntry>[_typing]);
    await tester.pump();
    h.assistant.add(const TextEntry(id: 't1', text: 'Reading now.'));
    await _pumpRead(tester);
    expect(h.voice.callOrder, <String>['speak']);

    await tester.tap(find.byIcon(Icons.mic_none));
    await _pumpRead(tester);
    final int stop = h.voice.callOrder.lastIndexOf('stop');
    final int listen = h.voice.callOrder.lastIndexOf('listen');
    expect(listen, greaterThan(stop));
    expect(stop, greaterThan(h.voice.callOrder.indexOf('speak')));
    expect(tester.takeException(), isNull);
  });
}
