// Extra everyday phrases covering the same rules as review_test.dart.
import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Tuesday, 4 pm.
final _now = DateTime(2026, 12, 22, 16);

LocalAgentResult _parse(String text) => LocalAgent.parse(text, _now);

void main() {
  const tasks = <(String, String, String?, String?)>[
    ('call mum at half past 5', 'call mum', '2026-12-22', '17:30'),
    ('remind me at quarter past 9pm to leave', 'leave', '2026-12-22', '21:15'),
    (
      'remind me tomorrow morning at quarter to 6 to wake up',
      'wake up',
      '2026-12-23',
      '05:45',
    ),
    ('wake me at 6 tomorrow', 'wake me', '2026-12-23', '06:00'),
    ('wake me up at half past 6', 'wake me up', '2026-12-23', '06:30'),
    ('pick up parcel on 15 jan', 'pick up parcel', '2027-01-15', null),
    (
      'remind me on jan 15 to pay the fee',
      'pay the fee',
      '2027-01-15',
      '09:00',
    ),
    ('remind me on the 3rd of march to call', 'call', '2027-03-03', '09:00'),
    // 30 November 2026 has already passed, so it means next year.
    ('book the cab on 30/11 at 10', 'book the cab', '2027-11-30', '10:00'),
    ('remind me by monday to submit', 'submit', '2026-12-28', '09:00'),
    ('remind me due friday to send it', 'send it', '2026-12-25', '09:00'),
    (
      'remind me to stretch at 7 in the morning',
      'stretch',
      '2026-12-23',
      '07:00',
    ),
    // At 4 pm, "tea at 3 in the afternoon" has already passed today, so the
    // next 3 pm is tomorrow.
    ('tea at 3 in the afternoon', 'tea', '2026-12-23', '15:00'),
    ('call gran at night', 'call gran', '2026-12-22', '21:00'),
    ('remind me at 8 at night to lock up', 'lock up', '2026-12-22', '20:00'),
    ('remind me 2 hours before my flight', 'flight', '2026-12-23', '09:00'),
    ('remind me an hour before the movie', 'movie', '2026-12-23', '09:00'),
    ('submit the form on 25/12', 'submit the form', '2026-12-25', null),
    ('call the plumber on 1/13', 'call the plumber', '2027-01-13', null),
    ('water the plants on sunday', 'water the plants', '2026-12-27', null),
    (
      'remind me to renew insurance on 1 feb',
      'renew insurance',
      '2027-02-01',
      '09:00',
    ),
    (
      'at 6 tomorrow remind me to feed the cat',
      'feed the cat',
      '2026-12-23',
      '18:00',
    ),
    // "7 in the morning" is 7 am, not 6 am.
    ('gym tomorrow at 7 in the morning', 'gym', '2026-12-23', '07:00'),
    (
      'remind me to call the electrician on 20/12 at 5',
      'call the '
          'electrician',
      '2027-12-20',
      '17:00',
    ),
    ('i finished the laundry', 'laundry', null, null),
  ];
  for (final (text, title, day, time) in tasks) {
    test('task: $text', () {
      final r = _parse(text);
      if (time == null && day == null) {
        expect(r, isA<CompleteTask>());
        expect((r as CompleteTask).words, title);
        return;
      }
      expect(r, isA<AddTask>());
      r as AddTask;
      expect(r.title, title);
      if (day != null) {
        expect(r.day.toString().substring(0, 10), day);
      }
      if (time != null) {
        expect(r.time?.toString(), time);
      }
    });
  }

  test('lead times said out loud', () {
    final flight = _parse('remind me 2 hours before my flight') as AddTask;
    expect(flight.title, 'flight');
    expect(flight.leadMinutes, 120);
    final movie = _parse('remind me an hour before the movie') as AddTask;
    expect(movie.title, 'movie');
    expect(movie.leadMinutes, 60);
  });

  test('more spending short forms', () {
    final r = _parse('spent 3 thousand on a monitor') as AddSpending;
    expect(r.amountMinorUnits, 300000);
    expect((_parse('75 for a coffee') as AddSpending).amountMinorUnits, 7500);
    expect(
      (_parse('dinner cost me 600') as AddSpending).category,
      'Eating out',
    );
    expect((_parse('electricity bill 1200') as AddSpending).category, 'Bills');
    expect((_parse('groceries 1500') as AddSpending).category, 'Groceries');
  });

  test('more refusals and questions', () {
    expect(_parse('my password is hunter2'), isA<RefusedSecret>());
    expect(_parse('what should I eat for lunch'), isA<Question>());
    expect(_parse('reschedule my dentist visit'), isA<NotUnderstood>());
    expect(_parse('postpone the meeting'), isA<NotUnderstood>());
    expect(_parse('move my 7am run to 8'), isA<NotUnderstood>());
  });

  test('clear commands about existing tasks', () {
    final DeleteTask deleted = _parse('delete the gym reminder') as DeleteTask;
    expect(deleted.words, 'gym');
    final DeleteTask removed = _parse('remove my dentist task') as DeleteTask;
    expect(removed.words, 'dentist');
    final UndoLast undone = _parse('undo the last one') as UndoLast;
    expect(undone, isA<UndoLast>());
  });

  test('changes to existing tasks keep what was not said', () {
    final ChangeTask moved = _parse('move gym to 7am') as ChangeTask;
    expect(moved.words, 'gym');
    expect(moved.time, const LocalTime(7, 0));
    expect(moved.day, isNull);
    expect(moved.title, isNull);
    expect(moved.leadMinutes, isNull);

    final ChangeTask rescheduled =
        _parse('reschedule the report to friday') as ChangeTask;
    expect(rescheduled.words, 'report');
    expect(rescheduled.day.toString().substring(0, 10), '2026-12-25');
    expect(rescheduled.time, isNull);

    final ChangeTask renamed =
        _parse('rename the gym task to workout') as ChangeTask;
    expect(renamed.words, 'gym task');
    expect(renamed.title, 'workout');
    expect(renamed.time, isNull);
    expect(renamed.day, isNull);
  });
}
