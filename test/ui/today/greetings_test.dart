import 'dart:math';

import 'package:aurora/ui/today/greetings.dart';
import 'package:flutter_test/flutter_test.dart';

const List<List<String>> _allPools = <List<String>>[
  greetMorning,
  greetAfternoon,
  greetEvening,
  greetNight,
  greetDone,
  greetEmpty,
  greetMonday,
  greetFriday,
  greetWeekend,
];

DateTime _at(int hour, [int minute = 0]) =>
    DateTime(2025, 12, 22, hour, minute);

void main() {
  test('there are 134 lines, copied exactly', () {
    expect(
      _allPools.fold<int>(0, (int n, List<String> p) => n + p.length),
      134,
    );
    expect(greetMorning, <String>[
      'Morning, {n}',
      "Look who's up",
      'Rise and sort of shine',
      'Coffee first, {n}?',
      'New day, same us',
      'Up before your alarm?',
      "Oh, it's you. Yay!",
      "Let's do this, {n}",
      'Plot twist: morning',
      'Stretch first, {n}',
      'Blink twice if awake',
      'Hi, sleepyhead',
      "Sun's up, so are we",
      'Fresh day, {n}',
      'The bed let you go?',
      'Eyes open. Bold move.',
      'Loading {n}... 12%',
      'Toast is a good start',
      'The pillow sends love',
      'Birds started without us',
      'Snooze lost. You won.',
      'You look awake-ish',
      'Brain still buffering?',
      'Main character time, {n}',
    ]);
    expect(greetAfternoon, <String>[
      'Hey, {n}',
      "Oh good, you're back",
      'Halfway there, {n}',
      'Post-lunch slump?',
      "How's it going, {n}?",
      'Still winning?',
      'What did I miss?',
      'There you are, {n}',
      'Psst. Hi, {n}',
      'Fancy seeing you here',
      'I was just tidying',
      'The plot thickens, {n}',
      'Miss me?',
      "Ta-da, it's me",
      'Tea break, {n}?',
      'Lunch was real, right?',
      'Still pretending to work?',
      "Snack o'clock, {n}?",
      "Blink. It's afternoon.",
      'The day has a plot now',
      'Act two, {n}',
      'Caffeine wearing off?',
      'Oh, hello again',
      'Water first, {n}',
    ]);
    expect(greetEvening, <String>[
      'Evening, {n}',
      'Home stretch, {n}',
      "Nearly sofa o'clock",
      'You made it, {n}',
      'Look at you go',
      'Dinner sorted?',
      'Shoes off, {n}',
      'Slow mode: on',
      'What a day, {n}',
      'Roll the credits',
      "Blanket o'clock",
      'Soft landing, {n}',
      'Feet up, {n}?',
      'The sofa misses you',
      'Day: survived',
      'Pyjamas are calling',
      "That's a wrap, {n}",
      'Couch reservation for {n}',
      'Snacks have clocked in',
      'Officially off duty?',
      'The kettle is ready',
      'Sunset did its thing',
      'You vs today: you won',
      'Socks optional, {n}',
    ]);
    expect(greetNight, <String>[
      'Still up, {n}?',
      'The owls say hi',
      'Psst, bed exists',
      'Tomorrow can wait',
      'Just us, then',
      'Night shift, {n}?',
      "Shh, I'm whispering",
      'Moon says hi, {n}',
      'Hello, night owl',
      'One more scroll?',
      'Even wifi is yawning',
      'Pillow is on hold, {n}',
      'Sleep called. Twice.',
      'Past your bedtime, {n}?',
      'The fridge heard you',
      'Stars are on shift',
      'Dreams are loading',
      'Plotting something, {n}?',
    ]);
    expect(greetDone, <String>[
      'All done. Show-off.',
      'Nothing left. Suspicious.',
      'Gold star, {n}',
      'List: defeated',
      'Mic drop, {n}',
      'Now we dance',
      'Tick, tick, boom',
      'Who are you, {n}?',
      'Zero left. Iconic.',
      'The list wants a rematch',
      'Smug is allowed, {n}',
      'Bow. Curtain. Snack.',
      'List went very quiet',
    ]);
    expect(greetEmpty, <String>[
      'Blissfully empty',
      'Plans? What plans?',
      'All yours, {n}',
      'So much nothing',
      'A blank page, {n}',
      'Nothing. Glorious.',
      'Even I have no notes',
      'Free as a bird, {n}',
      'Plot missing, enjoy',
      'Your list is on holiday',
      'Nap-shaped day, {n}?',
    ]);
    expect(greetMonday, <String>[
      'Monday. We meet again.',
      'Monday, but make it fun',
      'Be nice, Monday',
      'Monday found us, {n}',
      'Monday? In this economy?',
      'New week, who dis?',
    ]);
    expect(greetFriday, <String>[
      'Friday! Finally.',
      'Almost weekend, {n}',
      'Friday feeling, {n}?',
      "Friday o'clock, {n}",
      'Smells like weekend',
      'Friday looks good on you',
    ]);
    expect(greetWeekend, <String>[
      'No alarms, right?',
      'Weekend mode, {n}',
      'Pyjamas count, {n}',
      "Today's plan: vibes",
      'Zero emails, {n}',
      'Weekday? Never met her',
      'Do less, {n}',
      'Brunch counts as a plan',
    ]);
  });

  group('greetWith', () {
    test('fills in a name, trimmed', () {
      expect(greetWith('Morning, {n}', 'Devin'), 'Morning, Devin');
      expect(greetWith('Morning, {n}', '  Devin  '), 'Morning, Devin');
      expect(greetWith('Morning, {n}', 'Devin'), isNot(contains('{n}')));
      expect(greetWith("Look who's up", 'Devin'), "Look who's up");
    });

    test('drops the name phrase with no name or only spaces', () {
      expect(greetWith('Morning, {n}', ''), 'Morning');
      expect(greetWith('Morning, {n}', '   '), 'Morning');
      expect(greetWith('Coffee first, {n}?', ''), 'Coffee first?');
      expect(greetWith("How's it going, {n}?", ''), "How's it going?");
      expect(greetWith('All yours, {n}', ''), 'All yours');
      expect(greetWith('Still up, {n}?', ''), 'Still up?');
      expect(greetWith('hello, {n}', ''), 'Hello');
    });

    test('no line is left empty or with odd punctuation', () {
      for (final List<String> pool in _allPools) {
        for (final String line in pool) {
          for (final String name in <String>['', '   ', 'Devin']) {
            final String out = greetWith(line, name);
            expect(out, isNotEmpty, reason: '$line with "$name"');
            expect(out, isNot(contains('{n}')));
            expect(out.trim(), out);
            expect(out, isNot(contains('  ')));
            expect(out, isNot(startsWith(',')));
            expect(out, isNot(startsWith(' ')));
            expect(out, isNot(endsWith(' ')));
            expect(out, isNot(endsWith(',')));
            expect(out, isNot(contains(', ?')));
            expect(out, isNot(contains(',?')));
            expect(out, isNot(contains(',.')));
            expect(out, isNot(contains('\n')));
            expect(out[0], out[0].toUpperCase());
          }
        }
      }
    });
  });

  group('partOfDay', () {
    test('follows the phone clock at the named boundaries', () {
      expect(partOfDay(_at(4, 59)), DayPart.late);
      expect(partOfDay(_at(0)), DayPart.late);
      expect(partOfDay(_at(5)), DayPart.morning);
      expect(partOfDay(_at(11, 59)), DayPart.morning);
      expect(partOfDay(_at(12)), DayPart.afternoon);
      expect(partOfDay(_at(16, 59)), DayPart.afternoon);
      expect(partOfDay(_at(17)), DayPart.evening);
      expect(partOfDay(_at(21, 59)), DayPart.evening);
      expect(partOfDay(_at(22)), DayPart.late);
      expect(partOfDay(_at(23, 59)), DayPart.late);
    });

    test('plain greeting is the first line of the part of the day', () {
      expect(plainGreeting(_at(9), 'Devin'), 'Morning, Devin');
      expect(plainGreeting(_at(13), ''), 'Hey');
      expect(plainGreeting(_at(18), 'Devin'), 'Evening, Devin');
      expect(plainGreeting(_at(23), ''), 'Still up?');
    });
  });

  group('weekday lines', () {
    test('join the part-of-day pool from 5 am on the day itself', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      final DateTime friday = DateTime(2025, 12, 26, 13);
      final DateTime saturday = DateTime(2025, 12, 27, 9);
      final DateTime sunday = DateTime(2025, 12, 28, 19);
      final DateTime tuesday = DateTime(2025, 12, 23, 9);

      expect(
        greetingLines(GreetingPool.morning, monday),
        containsAll(greetMonday),
      );
      expect(greetingLines(GreetingPool.morning, monday).length, 30);
      expect(
        greetingLines(GreetingPool.afternoon, friday),
        containsAll(greetFriday),
      );
      expect(greetingLines(GreetingPool.afternoon, friday).length, 30);
      expect(
        greetingLines(GreetingPool.morning, saturday),
        containsAll(greetWeekend),
      );
      expect(
        greetingLines(GreetingPool.evening, sunday),
        containsAll(greetWeekend),
      );
      expect(greetingLines(GreetingPool.morning, tuesday), greetMorning);
    });

    test('do not join in the late hours before 5 am', () {
      final DateTime mondayEarly = DateTime(2025, 12, 22, 4, 59);
      final DateTime fridayEarly = DateTime(2025, 12, 26, 2);
      expect(weekdayLines(mondayEarly), isEmpty);
      expect(greetingLines(GreetingPool.late, mondayEarly), greetNight);
      expect(greetingLines(GreetingPool.late, fridayEarly), greetNight);
    });

    test('done and empty pools never get weekday lines', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      expect(greetingLines(GreetingPool.done, monday), greetDone);
      expect(greetingLines(GreetingPool.empty, monday), greetEmpty);
    });
  });

  group('greetingPoolFor', () {
    test('picks done, empty or the part of the day', () {
      expect(
        greetingPoolFor(
          now: _at(9),
          itemCount: 0,
          doneCount: 0,
          pendingLateOrBill: false,
        ),
        GreetingPool.empty,
      );
      expect(
        greetingPoolFor(
          now: _at(9),
          itemCount: 3,
          doneCount: 3,
          pendingLateOrBill: false,
        ),
        GreetingPool.done,
      );
      expect(
        greetingPoolFor(
          now: _at(9),
          itemCount: 3,
          doneCount: 2,
          pendingLateOrBill: false,
        ),
        GreetingPool.morning,
      );
      expect(
        greetingPoolFor(
          now: _at(14),
          itemCount: 3,
          doneCount: 1,
          pendingLateOrBill: false,
        ),
        GreetingPool.afternoon,
      );
      expect(
        greetingPoolFor(
          now: _at(18),
          itemCount: 3,
          doneCount: 1,
          pendingLateOrBill: false,
        ),
        GreetingPool.evening,
      );
      expect(
        greetingPoolFor(
          now: _at(23),
          itemCount: 3,
          doneCount: 1,
          pendingLateOrBill: false,
        ),
        GreetingPool.late,
      );
    });

    test('done and empty are not used when something is late or unpaid', () {
      for (final DateTime now in <DateTime>[
        _at(9),
        _at(14),
        _at(18),
        _at(23),
      ]) {
        expect(
          greetingPoolFor(
            now: now,
            itemCount: 0,
            doneCount: 0,
            pendingLateOrBill: true,
          ),
          greetingPoolFor(
            now: now,
            itemCount: 1,
            doneCount: 0,
            pendingLateOrBill: false,
          ),
        );
        expect(
          greetingPoolFor(
            now: now,
            itemCount: 2,
            doneCount: 2,
            pendingLateOrBill: true,
          ),
          greetingPoolFor(
            now: now,
            itemCount: 1,
            doneCount: 0,
            pendingLateOrBill: false,
          ),
        );
      }
    });
  });

  test('font size is 580 over the character count, whole and clamped', () {
    expect(greetingFontSize('a' * 10), 38);
    expect(greetingFontSize('a' * 16), 36);
    expect(greetingFontSize('a' * 20), 29);
    expect(greetingFontSize('a' * 25), 24);
    expect(greetingFontSize('a' * 40), 24);
    expect(greetingFontSize(''), 38);
  });

  group('turn-taking', () {
    test('keeps the same line until the pool changes', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      final GreetingChoice first = pickGreeting(
        memory: GreetingState.empty,
        pool: GreetingPool.morning,
        now: monday,
        random: Random(7),
      );
      final GreetingChoice again = pickGreeting(
        memory: first.state,
        pool: GreetingPool.morning,
        now: monday.add(const Duration(minutes: 20)),
        random: Random(99),
      );
      expect(again.template, first.template);
      expect(again.state.encode(), first.state.encode());
    });

    test('uses every line before any comes again, never twice in a row', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      final List<String> pool = greetingLines(GreetingPool.morning, monday);
      final Random random = Random(11);
      GreetingState state = GreetingState.empty;
      String? previous;
      for (int round = 0; round < 4; round++) {
        final Set<String> used = <String>{};
        for (int i = 0; i < pool.length; i++) {
          final GreetingChoice choice = pickGreeting(
            memory: state,
            pool: GreetingPool.morning,
            now: monday,
            random: random,
            advance: true,
          );
          expect(choice.template, isNot(previous));
          used.add(choice.template);
          previous = choice.template;
          state = choice.state;
        }
        expect(used, pool.toSet());
      }
    });

    test('entering a pool again moves to its next line', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      final Random random = Random(3);
      final GreetingChoice morning = pickGreeting(
        memory: GreetingState.empty,
        pool: GreetingPool.morning,
        now: monday,
        random: random,
      );
      final GreetingChoice done = pickGreeting(
        memory: morning.state,
        pool: GreetingPool.done,
        now: monday,
        random: random,
      );
      final GreetingChoice back = pickGreeting(
        memory: done.state,
        pool: GreetingPool.morning,
        now: monday,
        random: random,
      );
      expect(back.template, isNot(morning.template));
      expect(done.template, isIn(greetDone));
      expect(back.template, isIn(greetingLines(GreetingPool.morning, monday)));
    });

    test('the callback order is driven by the seed', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      String order(int seed) {
        final Random random = Random(seed);
        GreetingState state = GreetingState.empty;
        final List<String> out = <String>[];
        for (int i = 0; i < 7; i++) {
          final GreetingChoice choice = pickGreeting(
            memory: state,
            pool: GreetingPool.morning,
            now: monday,
            random: random,
            advance: true,
          );
          out.add(choice.template);
          state = choice.state;
        }
        return out.join('|');
      }

      expect(order(42), order(42));
      expect(order(42), isNot(order(43)));
    });

    test('the stored value round-trips and a broken value is empty', () {
      final DateTime monday = DateTime(2025, 12, 22, 9);
      final GreetingChoice first = pickGreeting(
        memory: GreetingState.empty,
        pool: GreetingPool.morning,
        now: monday,
        random: Random(5),
      );
      final GreetingState again = GreetingState.decode(first.state.encode());
      expect(again.encode(), first.state.encode());
      final GreetingChoice next = pickGreeting(
        memory: again,
        pool: GreetingPool.morning,
        now: monday,
        random: Random(5),
        advance: true,
      );
      expect(next.template, isNot(first.template));

      for (final String broken in <String>[
        '{oops',
        '',
        'null',
        '[]',
        '{"pools": 3}',
        '{"pools": {"morning": {"order": "x", "at": 0}}}',
        '{"pools": {"morning": {"order": [0, 0], "at": 0}}}',
      ]) {
        expect(
          GreetingState.decode(broken).encode(),
          GreetingState.empty.encode(),
        );
      }
      // An order that does not fit the pool it is used with is rebuilt.
      final GreetingState tooShort = GreetingState(
        activePool: 'morning',
        pools: <String, GreetingPoolState>{
          'morning': const GreetingPoolState(order: <int>[0], at: 0),
        },
      );
      final GreetingChoice rebuilt = pickGreeting(
        memory: tooShort,
        pool: GreetingPool.morning,
        now: monday,
        random: Random(1),
      );
      expect(
        rebuilt.template,
        isIn(greetingLines(GreetingPool.morning, monday)),
      );
    });
  });

  group('resolveGreeting', () {
    test('loading uses the plain first line and remembers nothing', () {
      final GreetingResolution r = resolveGreeting(
        now: _at(9),
        name: 'Devin',
        playful: true,
        loading: true,
        itemCount: 0,
        doneCount: 0,
        pendingLateOrBill: false,
        memory: GreetingState.empty,
        random: Random(1),
      );
      expect(r.text, 'Morning, Devin');
      expect(r.state, isNull);
      expect(r.interactive, isFalse);
      expect(r.playful, isTrue);
    });

    test('off uses the part-of-day first line even when done or empty', () {
      for (final (int hour, String expected) in <(int, String)>[
        (9, 'Morning'),
        (13, 'Hey'),
        (18, 'Evening'),
        (23, 'Still up?'),
      ]) {
        final GreetingResolution r = resolveGreeting(
          now: _at(hour),
          name: '',
          playful: false,
          loading: false,
          itemCount: 0,
          doneCount: 0,
          pendingLateOrBill: false,
          memory: GreetingState.empty,
          random: Random(1),
        );
        expect(r.text, expected);
        expect(r.state, isNull);
        expect(r.interactive, isFalse);
      }
    });

    test('on uses done and empty pools when the list allows it', () {
      final GreetingResolution done = resolveGreeting(
        now: _at(9),
        name: '',
        playful: true,
        loading: false,
        itemCount: 2,
        doneCount: 2,
        pendingLateOrBill: false,
        memory: GreetingState.empty,
        random: Random(2),
      );
      expect(done.text, isIn(greetDone.map((String l) => greetWith(l, ''))));
      expect(done.state, isNotNull);
      expect(done.interactive, isTrue);

      final GreetingResolution empty = resolveGreeting(
        now: _at(9),
        name: '',
        playful: true,
        loading: false,
        itemCount: 0,
        doneCount: 0,
        pendingLateOrBill: false,
        memory: GreetingState.empty,
        random: Random(2),
      );
      expect(empty.text, isIn(greetEmpty.map((String l) => greetWith(l, ''))));

      final GreetingResolution late = resolveGreeting(
        now: _at(9),
        name: '',
        playful: true,
        loading: false,
        itemCount: 2,
        doneCount: 2,
        pendingLateOrBill: true,
        memory: GreetingState.empty,
        random: Random(2),
      );
      expect(
        late.text,
        isIn(
          greetingLines(
            GreetingPool.morning,
            _at(9),
          ).map((String l) => greetWith(l, '')),
        ),
      );
    });
  });
}
