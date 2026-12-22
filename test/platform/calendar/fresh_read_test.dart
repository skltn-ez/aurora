import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// A sync pulls, then writes. Between the two the provider can change (the
// user edits on the phone's calendar app). Before every write or delete
// Aurora reads the event again and compares it with the state saved at the
// last sync: a changed event is pulled in instead of overwritten.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;
  late int id;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1', '2']));
    await env.settings.setString(SettingKeys.calendarHome, '1');
    sync = syncOf(env, native);
    id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await sync.sync();
  });

  tearDown(() => env.close());

  test('a delete of an event changed on the calendar pulls the change in '
      'instead', () async {
    final row = (await allEvents(env)).single;
    await env.calendar.deleteEvent(row.id, who: 'user');
    // The phone's calendar changes the event after this sync has read it.
    native.afterRead = (n) => n.eventOf(id)!.title = 'Dentist (moved by hand)';

    final r = await sync.sync();
    expect(r.pushedDeleted, 0);
    expect(native.deletes, isEmpty);
    expect(native.eventOf(id)!.title, 'Dentist (moved by hand)');
    final rows = await allEvents(env);
    expect(rows.single.title, 'Dentist (moved by hand)');
  });

  test(
    'a local edit is not written over a change made during the run',
    () async {
      final row = (await allEvents(env)).single;
      await env.calendar.upsertEvent(
        id: row.id,
        title: 'My dentist',
        day: row.day,
        startMinutes: row.startMinutes,
        endMinutes: row.endMinutes,
        allDay: row.allDay,
        timeZone: row.timeZone,
        source: row.source,
        externalId: row.externalId,
        who: 'user',
      );
      native.afterRead = (n) => n.eventOf(id)!.title = 'Dentist (phone)';

      final r = await sync.sync();
      expect(r.pushed, 0);
      expect(native.updates, isEmpty);
      expect(native.eventOf(id)!.title, 'Dentist (phone)');
      expect((await allEvents(env)).single.title, 'Dentist (phone)');
    },
  );

  test('an event that is now in another calendar is not written', () async {
    final row = (await allEvents(env)).single;
    await env.calendar.upsertEvent(
      id: row.id,
      title: 'My dentist',
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: row.source,
      externalId: row.externalId,
      who: 'user',
    );
    native.afterRead = (n) => n.eventOf(id)!.calendarId = '2';

    await sync.sync();
    expect(native.updates, isEmpty);
    expect(native.deletes, isEmpty);
    expect(native.eventOf(id)!.calendarId, '2');
    expect(native.eventOf(id)!.title, 'Dentist');
  });
}
