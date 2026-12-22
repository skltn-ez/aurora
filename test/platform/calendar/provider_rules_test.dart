import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/platform/calendar/calendar.dart';

import 'helpers.dart';

// The fake provider must refuse the writes CalendarContract.Events refuses
// (see https://developer.android.com/reference/android/provider/CalendarContract.Events):
// dtend for non-recurring events, duration for recurring ones, an
// eventTimezone always (UTC for all-day), and no end before the start.

EventWrite _write({
  String calendarId = '1',
  bool allDay = false,
  String? timeZone = 'Europe/London',
  String? rrule,
  required int startMs,
  required int endMs,
}) => EventWrite(
  calendarId: calendarId,
  title: 'Event',
  allDay: allDay,
  startMs: startMs,
  endMs: endMs,
  timeZone: timeZone,
  rrule: rrule,
);

void main() {
  late FakeCalendarNative native;

  setUp(() {
    native = FakeCalendarNative([]);
    native.calendars.add(native.cal('1'));
  });

  test(
    'a recurring insert is written with a duration, not an end time',
    () async {
      await native.insertEvent(
        _write(
          rrule: 'FREQ=WEEKLY;BYDAY=MO',
          startMs: utcMs(2025, 12, 22, 9),
          endMs: utcMs(2025, 12, 22, 9, 30),
        ),
      );
      final cols = native.inserts.single.toMap();
      expect(cols['duration'], 'PT1800S');
      expect(cols.containsKey('dtend'), isFalse);
      expect(cols['eventTimezone'], 'Europe/London');
    },
  );

  test('a recurring event is not given an end time on update', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Series',
      startMs: utcMs(2025, 12, 22, 9),
      endMs: utcMs(2025, 12, 22, 10),
      timeZone: 'Europe/London',
      rrule: 'FREQ=DAILY',
    );
    // Android refuses DTEND on an RRULE event; so must the fake.
    expect(
      () => native.updateEvent(
        id,
        _write(startMs: utcMs(2025, 12, 23, 9), endMs: utcMs(2025, 12, 23, 10)),
      ),
      throwsA(isA<StateError>()),
    );
    expect(native.eventOf(id)!.startMs, utcMs(2025, 12, 22, 9));
  });

  test('an event without a time zone is refused', () async {
    expect(
      () => native.insertEvent(
        _write(
          timeZone: null,
          startMs: utcMs(2025, 12, 23, 10),
          endMs: utcMs(2025, 12, 23, 11),
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(native.events, isEmpty);
  });

  test(
    'an all-day event is written in UTC whatever zone it came from',
    () async {
      final id = await native.insertEvent(
        _write(
          allDay: true,
          timeZone: 'Europe/London',
          startMs: utcMs(2025, 12, 25),
          endMs: utcMs(2025, 12, 26),
        ),
      );
      expect(native.eventOf(id)!.timeZone, 'UTC');
      expect(native.events, hasLength(1));
    },
  );

  test('an end before the start is refused', () async {
    expect(
      () => native.insertEvent(
        _write(startMs: utcMs(2025, 12, 23, 10), endMs: utcMs(2025, 12, 23, 9)),
      ),
      throwsA(isA<StateError>()),
    );
  });
}
