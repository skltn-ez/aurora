import 'package:aurora/platform/voice/src/pick_heard.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pickHeard', () {
    test('no guesses gives empty text', () {
      expect(pickHeard(const <SpeechGuess>[]), '');
    });

    test('keeps the first guess when there is no clear reason', () {
      expect(
        pickHeard(<SpeechGuess>[
          const SpeechGuess('watch the match', confidence: 0.2),
          const SpeechGuess('wash the match', confidence: 0.9),
        ]),
        'watch the match',
      );
    });

    test('guesses work with and without confidence', () {
      const String first = 'Reminder to watch scooter at 1 pm tomorrow';
      const String second = 'Reminder to wash scooter at 1 pm tomorrow';
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess(first), SpeechGuess(second)]),
        second,
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess(first, confidence: 0.4),
          SpeechGuess(second, confidence: 0.8),
        ]),
        second,
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('watch scooter', confidence: 0.8),
          SpeechGuess('wash scooter'),
        ]),
        'wash scooter',
      );
    });

    test('a later guess wins when its homophone fits the context', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('Reminder to watch scooter at 1 pm tomorrow'),
          SpeechGuess('Reminder to wash scooter at 1 pm tomorrow'),
        ]),
        'Reminder to wash scooter at 1 pm tomorrow',
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('wash the match at 6'),
          SpeechGuess('watch the match at 6'),
        ]),
        'watch the match at 6',
      );
    });

    test('the other guess must differ only in sound-alike words', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('watch scooter'),
          SpeechGuess('wash bike'),
        ]),
        'wash scooter',
      );
    });

    test('corrects the first guess when no guess has the meant word', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('Reminder to watch scooter at 1 pm tomorrow'),
        ]),
        'Reminder to wash scooter at 1 pm tomorrow',
      );
    });

    test('context may come before the word or after one small word', () {
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('Finish it next weak')]),
        'Finish it next week',
      );
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('watch the scooter')]),
        'wash the scooter',
      );
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('wash my car')]),
        'wash my car',
      );
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('watch my car')]),
        'wash my car',
      );
    });

    test('keeps sentences whose context does not match', () {
      for (final String text in const <String>[
        'watch the match',
        'watch a movie',
        'watch scooter videos',
        'watch car race',
        'wash the car stay',
        'wash the car',
        'watch the movie tonight',
      ]) {
        expect(pickHeard(<SpeechGuess>[SpeechGuess(text)]), text, reason: text);
      }
    });

    test('keeps capital letters', () {
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('Watch scooter')]),
        'Wash scooter',
      );
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('WATCH SCOOTER')]),
        'WASH SCOOTER',
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('Reminder to Watch scooter'),
          SpeechGuess('Reminder to wash scooter'),
        ]),
        'Reminder to Wash scooter',
      );
    });

    test('never changes numbers, times or names', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('remind me to wash scooter at 1 pm'),
          SpeechGuess('remind me to wash scooter at 2 pm'),
        ]),
        'remind me to wash scooter at 1 pm',
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('remind me to meet Sam at 5'),
          SpeechGuess('remind me to meet Sun at 5'),
        ]),
        'remind me to meet Sam at 5',
      );
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('remind me to watch scooter at 1 pm'),
          SpeechGuess('remind me to wash scooter at 2 pm'),
        ]),
        'remind me to wash scooter at 1 pm',
      );
    });

    test('every table rule changes with its context and stays without', () {
      for (final HeardRule rule in kHeardRules) {
        for (final String word in rule.after) {
          expect(
            pickHeard(<SpeechGuess>[SpeechGuess('${rule.heard} $word')]),
            '${rule.meant} $word',
          );
        }
        for (final String word in rule.before) {
          expect(
            pickHeard(<SpeechGuess>[SpeechGuess('$word ${rule.heard}')]),
            '$word ${rule.meant}',
          );
        }
        final String bare = '${rule.heard} qqq';
        expect(
          pickHeard(<SpeechGuess>[SpeechGuess(bare)]),
          bare,
          reason: '${rule.heard} should stay without context',
        );
      }
    });

    test('ordinary sentences with these words stay as they are', () {
      for (final String text in const <String>[
        'Mail the doctor',
        'Mail my friend the photos',
        'Need milk by 5 pm',
        'Groceries by tomorrow',
        'I need to go by 5 pm',
        'Submit the report by lunch',
        'Go to work by car',
        'What to buy today',
        'Pay by phone',
        'Pay extra today',
        'Pair the phone',
        'Hear back from the bank',
        'Text you two at 6',
        'Buy meat with mom',
        'Buy flour',
        'Buy a flower for mum',
        'Pay the internet bill',
        'Bring bread for the birds',
        'Next week is busy',
        'Buy a watch for dad',
        'Meet Sam next week',
      ]) {
        expect(pickHeard(<SpeechGuess>[SpeechGuess(text)]), text, reason: text);
      }
    });

    test('a bill named in two words is still a bill', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('Pair the electricity bill tomorrow'),
        ]),
        'Pay the electricity bill tomorrow',
      );
    });

    test('mail and meal use their own contexts', () {
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('male the letter')]),
        'mail the letter',
      );
      expect(
        pickHeard(const <SpeechGuess>[SpeechGuess('male breakfast')]),
        'meal breakfast',
      );
    });

    test('a clear homophone wins even when the first guess has confidence', () {
      expect(
        pickHeard(const <SpeechGuess>[
          SpeechGuess('male letter', confidence: 0.95),
          SpeechGuess('mail letter', confidence: 0.3),
        ]),
        'mail letter',
      );
    });
  });
}
