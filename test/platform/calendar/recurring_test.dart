import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// A repeating event is one series on the provider but one row per day in
// Aurora. Changing one row must change one occurrence only.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;
  late int seriesId;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1']));
    await env.settings.setString(SettingKeys.calendarHome, '1');
    sync = syncOf(env, native);
    seriesId = native.addEvent(
      calendarId: '1',
      title: 'Standup',
      startMs: utcMs(2025, 12, 22, 9),
      endMs: utcMs(2025, 12, 22, 9, 15),
      timeZone: 'Europe/London',
      rrule: 'FREQ=DAILY',
    );
  });

  tearDown(() => env.close());

  Future<CalendarEvent> dayRow(String day) async =>
      (await allEvents(env))
          .singleWhere((e) => e.title == 'Standup' && e.day == day);

  test('deleting one day of a series cancels only that day', () async {
    await sync.sync();
    final row = await dayRow('2025-12-24');
    await env.calendar.deleteEvent(row.id, who: 'user');

    final r = await sync.sync();
    expect(r.pushedDeleted, 1);
    expect(native.deletes, isEmpty, reason: 'the series must survive');
    expect(native.events.containsKey(seriesId), isTrue);
    expect(native.occurrenceCancels, [(seriesId, utcMs(2025, 12, 24, 9))]);

    // The other days are untouched, and the cancelled day stays gone.
    expect(await dayRow('2025-12-25'), isNotNull);
    final again = await sync.sync();
    expect(again.added, 0);
    expect((await allEvents(env)).any((e) => e.day == '2025-12-24'), isFalse);
  });

  test('editing one day of a series leaves the series start alone', () async {
    await sync.sync();
    final row = await dayRow('2025-12-24');
    await env.calendar.upsertEvent(
      id: row.id,
      title: row.title,
      day: row.day,
      startMinutes: 600,
      endMinutes: 630,
      allDay: false,
      timeZone: row.timeZone,
      source: row.source,
      externalId: row.externalId,
      who: 'user',
    );

    final r = await sync.sync();
    expect(r.pushed, 1);
    expect(native.events[seriesId]!.startMs, utcMs(2025, 12, 22, 9));
    expect(native.occurrenceEdits.single.$2, utcMs(2025, 12, 24, 9));

    // The edited day keeps its new time and nothing churns afterwards.
    final edited = await dayRow('2025-12-24');
    expect(edited.startMinutes, 600);
    final r2 = await sync.sync();
    expect(r2.added, 0);
    expect(r2.deleted, 0);
    expect(r2.updated, 0);
    expect(r2.pushed, 0);
    expect((await dayRow('2025-12-24')).startMinutes, 600);
  });

  test('a repeating occurrence cannot move calendar: it goes back and is '
      'reported', () async {
    native.calendars.add(native.cal('2'));
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1', '2']));
    await sync.sync();
    final row = await dayRow('2025-12-24');
    await env.calendar.upsertEvent(
      id: row.id,
      title: row.title,
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: '2',
      externalId: row.externalId,
      who: 'user',
    );

    final r = await sync.sync();
    expect(r.moved, 0);
    expect(r.errors.single, contains('repeating'));
    expect(native.inserts, isEmpty);
    expect(native.deletes, isEmpty);
    expect(native.events[seriesId]!.calendarId, '1');
    expect((await dayRow('2025-12-24')).source, '1');
  });
}
