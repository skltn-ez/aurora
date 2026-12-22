import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// Copies between calendars: only out of calendars the user can write to
// (holidays and birthdays are read-only), only the next 30 days of a
// repeating event, and only copies that carry this app's marker are ever
// deleted.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1', '2']));
    await env.settings.setString(SettingKeys.calendarHome, '1');
    await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  test(
    'nothing is copied out of a read-only calendar such as holidays',
    () async {
      native.calendars[1] = native.cal('2', name: 'Holidays', writable: false);
      native.addEvent(
        calendarId: '2',
        title: 'Christmas Day',
        allDay: true,
        startMs: utcMs(2025, 12, 25),
        endMs: utcMs(2025, 12, 26),
        timeZone: 'UTC',
      );
      final r = await sync.sync();
      expect(r.copiesAdded, 0);
      expect(native.events, hasLength(1));
      expect(native.inserts, isEmpty);
    },
  );

  test('a repeating event is copied for the next 30 days only', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Standup',
      startMs: utcMs(2025, 12, 22, 9),
      endMs: utcMs(2025, 12, 22, 9, 15),
      timeZone: 'Europe/London',
      rrule: 'FREQ=DAILY',
    );
    await sync.sync();

    final copies = native.events.values.where((e) => e.calendarId == '2');
    // Today (22 Dec) to 21 Jan inclusive: 31 days, nothing later.
    expect(copies, hasLength(31));
    expect(copies.every((e) => e.startMs < utcMs(2026, 1, 22)), isTrue);
  });

  test(
    'a copy is deleted only if it still carries this app\'s marker',
    () async {
      final origId = native.addEvent(
        calendarId: '1',
        title: 'Dentist',
        startMs: utcMs(2025, 12, 23, 10),
        endMs: utcMs(2025, 12, 23, 11),
        timeZone: 'Europe/London',
      );
      await sync.sync();
      final copyId = native.events.values
          .singleWhere((e) => e.calendarId == '2')
          .id;

      // The original goes away, so its copy is an orphan. Calendar 2 is read
      // first; then someone rewrites the copy's description (it is no longer
      // Aurora's) before the orphan is cleaned up.
      native.events.remove(origId);
      native.calendars
        ..clear()
        ..addAll([native.cal('2'), native.cal('1')]);
      native.afterRead = (n) =>
          n.eventOf(copyId)!.description = 'Bring a friend';

      await sync.sync();
      expect(native.eventOf(copyId), isNotNull);
      expect(native.deletes, isNot(contains(copyId)));
    },
  );
}
