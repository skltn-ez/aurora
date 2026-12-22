import 'dart:async';

import 'package:aurora/platform/voice/src/locale.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Subscribes to [voice.listen] and returns the events plus a done future.
({
  List<VoiceEvent> events,
  Completer<void> done,
  StreamSubscription<VoiceEvent> sub,
})
_listen(Voice voice) {
  final events = <VoiceEvent>[];
  final done = Completer<void>();
  final sub = voice.listen().listen(events.add, onDone: done.complete);
  return (events: events, done: done, sub: sub);
}

void main() {
  group('PhoneVoice.listen', () {
    test('emits partials and ends with Heard on finish', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      recognizer.say('remind me');
      recognizer.say('remind me to call');
      await voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<PartialWords>(), hasLength(2));
      expect(run.events.last, isA<Heard>());
      expect((run.events.last as Heard).text, 'remind me to call');
      expect(recognizer.stopCalls, 1);
    });

    test('uses the final words the recognizer returns', () async {
      final recognizer = FakeRecognizer()..stopResult = 'final words';
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      recognizer.say('partial');
      await voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect((run.events.last as Heard).text, 'final words');
    });

    test('5 seconds of silence ends listening', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(
        recognizer: recognizer,
        silence: const Duration(milliseconds: 50),
        max: const Duration(seconds: 30),
      );
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(recognizer.stopCalls, 1);
      expect(run.events.last, isA<Heard>());
      expect((run.events.last as Heard).text, isEmpty);
    });

    test('sound resets the silence timer', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(
        recognizer: recognizer,
        silence: const Duration(milliseconds: 120),
        max: const Duration(seconds: 30),
      );
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      // Keep it "noisy" past two silence windows, then go quiet.
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        recognizer.loud(0.5);
      }
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(recognizer.stopCalls, 1);
      expect(run.events.last, isA<Heard>());
    });

    test('max duration ends listening even with sound', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(
        recognizer: recognizer,
        silence: const Duration(seconds: 30),
        max: const Duration(milliseconds: 80),
      );
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(recognizer.stopCalls, 1);
      expect(run.events.last, isA<Heard>());
    });

    test('a second listen ends the first with what it heard', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(recognizer: recognizer);
      final first = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      recognizer.say('first try');
      final second = _listen(voice);
      await until(() => recognizer.listenCalls == 2);

      await first.done.future.timeout(const Duration(seconds: 2));
      await first.sub.cancel();
      await second.sub.cancel();

      expect(first.events.last, isA<Heard>());
      expect((first.events.last as Heard).text, 'first try');
      expect(recognizer.cancelCalls, greaterThanOrEqualTo(1));
    });

    test('cancelling the subscription stops the recognizer', () async {
      final recognizer = FakeRecognizer();
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);

      await until(() => recognizer.listenCalls == 1);
      await run.sub.cancel();
      await until(() => recognizer.cancelCalls == 1);
    });

    test('denied permission gives noPermission', () async {
      final permissions = FakePermissions()
        ..statusResults.addAll([MicAccess.denied])
        ..requestResults.addAll([MicAccess.denied]);
      final voice = buildPhone(permissions: permissions);
      final run = _listen(voice);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.single as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.noPermission);
      expect(problem.message, isNotEmpty);
      expect(permissions.requestCalls, 1);
    });

    test('permanently denied gives permanentlyDenied without asking', () async {
      final permissions = FakePermissions()
        ..statusResults.addAll([MicAccess.permanentlyDenied]);
      final voice = buildPhone(permissions: permissions);
      final run = _listen(voice);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.single as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.permanentlyDenied);
      expect(permissions.requestCalls, 0);
    });

    test('restricted gives unavailable', () async {
      final permissions = FakePermissions()
        ..statusResults.addAll([MicAccess.restricted]);
      final voice = buildPhone(permissions: permissions);
      final run = _listen(voice);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.single as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.unavailable);
    });

    test('a phone without speech recognition gives unavailable', () async {
      final recognizer = FakeRecognizer()..available = false;
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.single as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.unavailable);
      expect(recognizer.listenCalls, 0);
    });

    test('recognizer failure gives failed', () async {
      final recognizer = FakeRecognizer()..throwOnListen = true;
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.single as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.failed);
    });

    test('finish with no listen does nothing', () async {
      final voice = buildPhone();
      await voice.finish();
    });
  });

  group('PhoneVoice.speak', () {
    test('reads text aloud and stopSpeaking stops it', () async {
      final speaker = FakeSpeaker();
      final voice = buildPhone(speaker: speaker);
      final spoken = voice.speak('hello there');
      await until(() => speaker.spoken.length == 1);
      await voice.stopSpeaking();
      await spoken;
      expect(speaker.spoken, ['hello there']);
      expect(speaker.stopCalls, greaterThanOrEqualTo(1));
    });
  });

  group('pickLocaleId', () {
    const supported = ['en_US', 'en_GB', 'fr_FR', 'hi_IN'];

    test('exact language and region wins', () {
      expect(pickLocaleId(supported, 'fr-FR'), 'fr_FR');
      expect(pickLocaleId(supported, 'HI-in'), 'hi_IN');
    });

    test('same language different region', () {
      expect(pickLocaleId(supported, 'en-AU'), 'en_US');
    });

    test('unknown language falls back to English', () {
      expect(pickLocaleId(supported, 'de-DE'), 'en_US');
    });

    test('plain en preferred when present', () {
      expect(pickLocaleId(['fr', 'en', 'en_US'], 'de'), 'en');
    });

    test('empty supported gives null', () {
      expect(pickLocaleId(const [], 'en'), isNull);
    });
  });
}
