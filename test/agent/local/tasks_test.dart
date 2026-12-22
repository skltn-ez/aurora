import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fixed clock: Monday 2025-12-22 09:00 UTC.
final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text, [DateTime? now]) =>
    LocalAgent.parse(text, now ?? clock);

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String hm(LocalTime? t) =>
    t == null ? '-' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('AddTask', () {
    final List<(String, void Function(AddTask))> cases =
        <(String, void Function(AddTask))>[
          (
            'remind me to call mum at 6',
            (AddTask t) {
              expect(t.title, 'call mum');
              expect(ymd(t.day), '2025-12-22');
              expect(hm(t.time), '18:00');
              expect(t.leadMinutes, 10);
              expect(t.repeat.type, RepeatType.never);
            },
          ),
          (
            'remind me to pay rent tomorrow at 9am',
            (AddTask t) {
              expect(t.title, 'pay rent');
              expect(ymd(t.day), '2025-12-23');
              expect(hm(t.time), '9:00');
            },
          ),
          (
            'remind me to water the plants tonight at 8',
            (AddTask t) {
              expect(t.title, 'water the plants');
              expect(ymd(t.day), '2025-12-22');
              expect(hm(t.time), '20:00');
            },
          ),
          (
            'set a reminder to call the dentist on friday at 10 am',
            (AddTask t) {
              expect(t.title, 'call the dentist');
              expect(ymd(t.day), '2025-12-26');
              expect(hm(t.time), '10:00');
            },
          ),
          (
            'remind me in 20 minutes to stretch',
            (AddTask t) {
              expect(t.title, 'stretch');
              expect(ymd(t.day), '2025-12-22');
              expect(hm(t.time), '9:20');
            },
          ),
          (
            'remind me in 2 hours to check oven',
            (AddTask t) {
              expect(t.title, 'check oven');
              expect(hm(t.time), '11:00');
            },
          ),
          (
            'remind me in an hour to call',
            (AddTask t) {
              expect(t.title, 'call');
              expect(hm(t.time), '10:00');
            },
          ),
          (
            'remind me in 3 days to renew passport',
            (AddTask t) {
              expect(t.title, 'renew passport');
              expect(ymd(t.day), '2025-12-25');
              expect(hm(t.time), '9:00');
            },
          ),
          (
            'add buy a gift for Maya to my tasks',
            (AddTask t) {
              expect(t.title, 'buy a gift for Maya');
              expect(ymd(t.day), '2025-12-22');
              expect(t.time, isNull);
              expect(t.leadMinutes, 0);
            },
          ),
          (
            'remember to buy milk',
            (AddTask t) {
              expect(t.title, 'buy milk');
              expect(t.time, isNull);
            },
          ),
          (
            'remind me to submit the report on the 5th',
            (AddTask t) {
              expect(t.title, 'submit the report');
              expect(ymd(t.day), '2026-01-05');
              expect(hm(t.time), '9:00');
            },
          ),
          (
            'remind me to buy stamps on the 3rd',
            (AddTask t) {
              expect(ymd(t.day), '2026-01-03');
            },
          ),
          (
            'call mum at 5:30pm',
            (AddTask t) {
              expect(t.title, 'call mum');
              expect(hm(t.time), '17:30');
            },
          ),
          (
            'remind me at 17:30 to leave',
            (AddTask t) {
              expect(t.title, 'leave');
              expect(hm(t.time), '17:30');
            },
          ),
          (
            'remind me to leave at 5:30',
            (AddTask t) {
              expect(hm(t.time), '17:30');
            },
          ),
          (
            'remind me to call mum at 6pm',
            (AddTask t) {
              expect(hm(t.time), '18:00');
            },
          ),
          (
            'REMIND ME TO CALL MUM AT 6',
            (AddTask t) {
              expect(t.title, 'CALL MUM');
              expect(hm(t.time), '18:00');
            },
          ),
          (
            'remind   me   to   call   mum   at   6',
            (AddTask t) {
              expect(t.title, 'call mum');
              expect(hm(t.time), '18:00');
            },
          ),
          (
            'remind me to wake up at 7',
            (AddTask t) {
              // 7:00 is already past at 09:00, so it moves to tomorrow.
              expect(ymd(t.day), '2025-12-23');
              expect(hm(t.time), '7:00');
            },
          ),
          (
            'remind me to submit at noon tomorrow',
            (AddTask t) {
              expect(ymd(t.day), '2025-12-23');
              expect(hm(t.time), '12:00');
            },
          ),
          (
            'remind me to wake at midnight',
            (AddTask t) {
              expect(ymd(t.day), '2025-12-23');
              expect(hm(t.time), '0:00');
            },
          ),
          (
            'remind me to call at 12',
            (AddTask t) {
              expect(hm(t.time), '12:00');
              expect(ymd(t.day), '2025-12-22');
            },
          ),
          (
            'remind me to call mum on the 31st',
            (AddTask t) {
              expect(ymd(t.day), '2025-12-31');
            },
          ),
          (
            'new task: pick up dry cleaning tomorrow',
            (AddTask t) {
              expect(t.title, 'pick up dry cleaning');
              expect(ymd(t.day), '2025-12-23');
              expect(t.time, isNull);
            },
          ),
          (
            'to my list: buy stamps',
            (AddTask t) {
              expect(t.title, 'buy stamps');
              expect(t.time, isNull);
            },
          ),
          (
            'add this to my tasks: water plants',
            (AddTask t) {
              expect(t.title, 'water plants');
            },
          ),
          (
            'new reminder: pay electricity bill friday',
            (AddTask t) {
              expect(t.title, 'pay electricity bill');
              expect(ymd(t.day), '2025-12-26');
              expect(hm(t.time), '9:00');
            },
          ),
          (
            'please remind me about the meeting at 3',
            (AddTask t) {
              expect(t.title, 'meeting');
              expect(hm(t.time), '15:00');
            },
          ),
          (
            'remind me to buy milk and eggs',
            (AddTask t) {
              // "and eggs" is part of the title, not a second command.
              expect(t.title, 'buy milk and eggs');
            },
          ),
          (
            'buy milk',
            (AddTask t) {
              expect(t.title, 'buy milk');
              expect(t.time, isNull);
            },
          ),
          (
            'water the plants',
            (AddTask t) {
              expect(t.title, 'water the plants');
            },
          ),
          (
            'remind me to call mum at 25:00',
            (AddTask t) {
              // 25:00 is not a time; the reminder falls back to the default
              // and the invalid clock does not leak into the title.
              expect(t.title, 'call mum');
              expect(hm(t.time), '9:00');
              expect(ymd(t.day), '2025-12-23');
            },
          ),
        ];

    for (final (String text, void Function(AddTask) check) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<AddTask>(), reason: text);
        check(result as AddTask);
      });
    }
  });

  group('AddTask with repeats', () {
    test('"remind me to stretch every day"', () {
      final AddTask t = p('remind me to stretch every day') as AddTask;
      expect(t.title, 'stretch');
      expect(t.repeat.type, RepeatType.daily);
      expect(ymd(t.day), '2025-12-23');
      expect(hm(t.time), '9:00');
    });

    test('"remind me to gym every weekday at 6"', () {
      final AddTask t = p('remind me to gym every weekday at 6') as AddTask;
      expect(t.title, 'gym');
      expect(t.repeat.type, RepeatType.weekdays);
      expect(hm(t.time), '18:00');
    });

    // Bare repeated phrases are habits, matching the design's habit()
    // rule which runs before plain task parsing.
    test('"water the plants every morning at 7" is a habit', () {
      final AddHabit h = p('water the plants every morning at 7') as AddHabit;
      expect(h.name, 'Water the plants');
      expect(h.kind, HabitKind.check);
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '7:00');
    });

    test('"remind me next friday to submit taxes"', () {
      final AddTask t = p('remind me next friday to submit taxes') as AddTask;
      expect(t.title, 'submit taxes');
      expect(ymd(t.day), '2025-12-26');
      expect(hm(t.time), '9:00');
    });

    test('"remind me on monday at noon to call"', () {
      final AddTask t = p('remind me on monday at noon to call') as AddTask;
      expect(t.title, 'call');
      // "on monday" said on a Monday means today.
      expect(ymd(t.day), '2025-12-22');
      expect(hm(t.time), '12:00');
    });

    test('"remind me to exercise every evening"', () {
      final AddTask t = p('remind me to exercise every evening') as AddTask;
      expect(t.repeat.type, RepeatType.daily);
      expect(hm(t.time), '19:00');
    });

    test('"water plants every day at 7pm" is a habit', () {
      final AddHabit h = p('water plants every day at 7pm') as AddHabit;
      expect(h.name, 'Water plants');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '19:00');
    });

    test('"take medicine every night at 10" is a habit', () {
      final AddHabit h = p('take medicine every night at 10') as AddHabit;
      expect(h.name, 'Take medicine');
      expect(h.repeat.type, RepeatType.daily);
      expect(hm(h.time), '22:00');
    });

    test('"remind me to stretch every mon, wed and fri"', () {
      final AddTask t =
          p('remind me to stretch every mon, wed and fri') as AddTask;
      expect(t.title, 'stretch');
      expect(t.repeat.type, RepeatType.weekly);
      expect(t.repeat.days, {1, 3, 5});
    });
  });

  group('times near midnight and month end', () {
    test('"in 30 minutes" crosses midnight', () {
      final late = DateTime.utc(2025, 12, 22, 23, 30);
      final AddTask t = p('remind me to sleep in 30 minutes', late) as AddTask;
      expect(ymd(t.day), '2025-12-23');
      expect(hm(t.time), '0:00');
    });

    test('"on the 31st" from December', () {
      final AddTask t = p('remind me to call on the 31st') as AddTask;
      expect(ymd(t.day), '2025-12-31');
    });

    test('"on the 29th" on a leap February', () {
      final leap = DateTime.utc(2024, 2, 28, 9);
      final AddTask t = p('remind me to call on the 29th', leap) as AddTask;
      expect(ymd(t.day), '2024-02-29');
    });

    test('"on the 29th" on a non-leap February', () {
      final plain = DateTime.utc(2025, 2, 28, 9);
      final AddTask t = p('remind me to call on the 29th', plain) as AddTask;
      expect(ymd(t.day), '2025-03-29');
    });

    test('"on the 31st at 9" after the time means next month', () {
      final jan31 = DateTime.utc(2025, 1, 31, 10);
      final AddTask t =
          p('remind me to call on the 31st at 9', jan31) as AddTask;
      expect(ymd(t.day), '2025-03-31');
      expect(hm(t.time), '9:00');
    });
  });

  group('CompleteTask', () {
    final List<(String, String)> cases = <(String, String)>[
      ('mark the report as done', 'the report'),
      ('done with laundry', 'laundry'),
      ('finish the dishes', 'the dishes'),
      ('complete the taxes', 'the taxes'),
      ('tick off the boxes', 'the boxes'),
      ('check off groceries', 'groceries'),
    ];
    for (final (String text, String words) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<CompleteTask>(), reason: text);
        expect((result as CompleteTask).words, words);
      });
    }
  });

  group('Several', () {
    test('"add milk and eggs to my list and remind me to call mum at 6"', () {
      final LocalAgentResult result = p(
        'add milk and eggs to my list and remind me to call mum at 6',
      );
      expect(result, isA<Several>());
      final Several several = result as Several;
      expect(several.results, hasLength(2));
      final AddTask first = several.results[0] as AddTask;
      expect(first.title, 'milk and eggs');
      final AddTask second = several.results[1] as AddTask;
      expect(second.title, 'call mum');
      expect(hm(second.time), '18:00');
    });

    test('"remember that I\'m vegetarian and remind me to call mum"', () {
      final LocalAgentResult result = p(
        "remember that I'm vegetarian and remind me to call mum",
      );
      expect(result, isA<Several>());
      final Several several = result as Several;
      expect(several.results[0], isA<RememberFact>());
      expect(several.results[1], isA<AddTask>());
    });
  });

  group('spans', () {
    test('title, time and amount spans point into the source', () {
      final AddTask t = p('remind me to call mum at 6') as AddTask;
      expect(t.spans.title!.textIn('remind me to call mum at 6'), 'call mum');
      expect(t.spans.time!.textIn('remind me to call mum at 6'), 'at 6');
    });

    test('spending amount span covers the number', () {
      final AddSpending s = p('spent 250 on groceries') as AddSpending;
      expect(s.spans.amount!.textIn('spent 250 on groceries'), '250');
    });
  });
}
