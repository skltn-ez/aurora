import 'dart:async';

import 'package:aurora/platform/voice/src/locale.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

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

const String _watch = 'Reminder to watch scooter at 1 pm tomorrow';
const String _wash = 'Reminder to wash scooter at 1 pm tomorrow';

void main() {
  group('PhoneVoice guesses', () {
    test('partial words still show the first guess', () async {
      final recognizer = FakeRecognizer()
        ..stopGuesses = const <SpeechGuess>[
          SpeechGuess(_watch),
          SpeechGuess(_wash),
        ];
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);
      await until(() => recognizer.listenCalls == 1);

      recognizer.sayGuesses(const <SpeechGuess>[
        SpeechGuess(_watch),
        SpeechGuess(_wash),
      ]);
      await until(() => run.events.whereType<PartialWords>().isNotEmpty);
      expect(run.events.whereType<PartialWords>().single.text, _watch);

      await voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      expect((run.events.last as Heard).text, _wash);
    });

    test('final guesses pick the sentence with matching context', () async {
      final recognizer = FakeRecognizer()
        ..stopGuesses = const <SpeechGuess>[
          SpeechGuess(_watch),
          SpeechGuess(_wash),
        ];
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);
      await until(() => recognizer.listenCalls == 1);

      await voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      expect((run.events.last as Heard).text, _wash);
    });

    test('only the first guess is corrected when needed', () async {
      final recognizer = FakeRecognizer()
        ..stopGuesses = const <SpeechGuess>[SpeechGuess(_watch)];
      final voice = buildPhone(recognizer: recognizer);
      final run = _listen(voice);
      await until(() => recognizer.listenCalls == 1);

      await voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      expect((run.events.last as Heard).text, _wash);
    });

    test(
      'finish waits for a final result that arrives just after stop',
      () async {
        final recognizer = FakeRecognizer()..stopResult = null;
        final voice = buildPhone(
          recognizer: recognizer,
          finishWait: const Duration(milliseconds: 500),
        );
        final run = _listen(voice);
        await until(() => recognizer.listenCalls == 1);
        recognizer.sayGuesses(const <SpeechGuess>[SpeechGuess(_watch)]);

        final finishing = voice.finish();
        await until(() => recognizer.stopCalls == 1);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        recognizer.sayGuesses(const <SpeechGuess>[
          SpeechGuess(_watch),
          SpeechGuess(_wash),
        ], isFinal: true);
        await finishing.timeout(const Duration(milliseconds: 200));
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();

        expect((run.events.last as Heard).text, _wash);
      },
    );

    test(
      'finish falls back to the last partial guesses after the wait',
      () async {
        final recognizer = FakeRecognizer()..stopResult = null;
        final voice = buildPhone(
          recognizer: recognizer,
          finishWait: const Duration(milliseconds: 30),
        );
        final run = _listen(voice);
        await until(() => recognizer.listenCalls == 1);
        recognizer.sayGuesses(const <SpeechGuess>[SpeechGuess(_watch)]);

        await voice.finish().timeout(const Duration(seconds: 1));
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();

        expect((run.events.last as Heard).text, _wash);
      },
    );

    test('a cancelled listen still sends nothing while finish waits', () async {
      final recognizer = FakeRecognizer()..stopResult = null;
      final voice = buildPhone(
        recognizer: recognizer,
        finishWait: const Duration(milliseconds: 500),
      );
      final run = _listen(voice);
      await until(() => recognizer.listenCalls == 1);
      recognizer.say('watch scooter');

      final finishing = voice.finish();
      await until(() => recognizer.stopCalls == 1);
      await run.sub.cancel();
      await finishing.timeout(const Duration(milliseconds: 200));

      expect(run.events.whereType<Heard>(), isEmpty);
      expect(run.events.whereType<VoiceProblem>(), isEmpty);
      expect(recognizer.cancelCalls, greaterThanOrEqualTo(1));
    });
  });

  group('pickLocaleId regions', () {
    test('South Asian English prefers en_IN, then en_GB, then en_US', () {
      const List<String> all = <String>['en_US', 'en_GB', 'en_IN', 'fr_FR'];
      for (final String device in const <String>[
        'en-NP',
        'en-BD',
        'en-LK',
        'en-PK',
        'en-BT',
        'en-IN',
      ]) {
        expect(pickLocaleId(all, device), 'en_IN', reason: device);
      }
      expect(pickLocaleId(const <String>['en_US', 'en_GB'], 'en-NP'), 'en_GB');
      expect(pickLocaleId(const <String>['en_US'], 'en-NP'), 'en_US');
    });

    test('plain or other English prefers en_US, then en_GB', () {
      expect(pickLocaleId(const <String>['en_GB', 'en_US'], 'en'), 'en_US');
      expect(pickLocaleId(const <String>['en_GB', 'en_US'], 'en-AU'), 'en_US');
      expect(pickLocaleId(const <String>['fr', 'en', 'en_US'], 'en'), 'en_US');
      expect(pickLocaleId(const <String>['en_GB', 'fr'], 'en'), 'en_GB');
    });

    test('an exact match always wins', () {
      expect(pickLocaleId(const <String>['en_IN', 'en_US'], 'en-US'), 'en_US');
      expect(pickLocaleId(const <String>['en_US', 'en_GB'], 'en-GB'), 'en_GB');
      expect(pickLocaleId(const <String>['en_US', 'en_NP'], 'en-NP'), 'en_NP');
    });
  });
}
