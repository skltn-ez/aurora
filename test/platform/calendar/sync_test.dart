import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await chooseCalendars(env, ['1', '2'], home: '1');
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  test('pulls provider events once and then writes nothing', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    native.addEvent(
      calendarId: '1',
      title: 'Holiday',
      allDay: true,
      startMs: utcMs(2025, 12, 25),
      endMs: utcMs(2025, 12, 26),
    );

    final r1 = await sync.sync();
    expect(r1.mode, 'both');
    expect(r1.added, 2);

    final rows = await allEvents(env);
    expect(rows, hasLength(2));
    final dentist = rows.firstWhere((e) => e.title == 'Dentist');
    expect(dentist.day, '2025-12-23');
    expect(dentist.startMinutes, 600);
    expect(dentist.endMinutes, 660);
    expect(dentist.source, '1');
    final holiday = rows.firstWhere((e) => e.title == 'Holiday');
    expect(holiday.allDay, isTrue);
    expect(holiday.startMinutes, isNull);
    expect(holiday.day, '2025-12-25');

    final logs = await changeLogCount(env);
    final r2 = await sync.sync();
    expect(r2.added, 0);
    expect(r2.updated, 0);
    expect(await changeLogCount(env), logs);
  });

  test('remote edits pull and local edits push', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    var row = (await allEvents(env)).single;

    // Remote edit.
    native.eventOf(id)!.title = 'Dentist moved';
    final r1 = await sync.sync();
    expect(r1.updated, 1);
    row = (await allEvents(env)).single;
    expect(row.title, 'Dentist moved');

    // Local edit.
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
    final r2 = await sync.sync();
    expect(r2.pushed, 1);
    expect(native.eventOf(id)!.title, 'My dentist');

    // Converged: nothing left to do.
    final r3 = await sync.sync();
    expect(r3.pushed, 0);
    expect(r3.updated, 0);
  });

  test('conflict: provider wins and the local version is logged', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    final row = (await allEvents(env)).single;

    native.eventOf(id)!.title = 'Remote title';
    await env.calendar.upsertEvent(
      id: row.id,
      title: 'Local title',
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: row.source,
      externalId: row.externalId,
      who: 'user',
    );
    final r = await sync.sync();
    expect(r.conflicts, 1);
    expect((await allEvents(env)).single.title, 'Remote title');
    final logs = await env.db.select(env.db.changeLogs).get();
    expect(
      logs.where((l) => l.kind == 'calendar').length,
      greaterThanOrEqualTo(2),
    );
  });

  test('read-only calendars are never written', () async {
    native.calendars[1] = native.cal('2', writable: false);
    final id = native.addEvent(
      calendarId: '2',
      title: 'Shared',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    final row = (await allEvents(env)).single;

    await env.calendar.upsertEvent(
      id: row.id,
      title: 'Local edit',
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: row.source,
      externalId: row.externalId,
      who: 'user',
    );
    final r1 = await sync.sync();
    expect(r1.pushed, 0);
    expect(native.eventOf(id)!.title, 'Shared');

    // Remote changes still come through.
    native.eventOf(id)!.title = 'Remote edit';
    await sync.sync();
    expect((await allEvents(env)).single.title, 'Remote edit');
  });

  test('read sync way pulls but never writes', () async {
    await env.settings.setString(SettingKeys.calendarSyncWay, 'read');
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    final row = (await allEvents(env)).single;
    await env.calendar.upsertEvent(
      id: row.id,
      title: 'Local edit',
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: row.source,
      externalId: row.externalId,
      who: 'user',
    );
    final r = await sync.sync();
    expect(r.mode, 'read');
    expect(r.pushed, 0);
    expect(native.eventOf(id)!.title, 'Dentist');
    expect(native.inserts, isEmpty);
    expect(native.deletes, isEmpty);
  });

  test('remote and local deletions propagate', () async {
    final remote = native.addEvent(
      calendarId: '1',
      title: 'Gone remotely',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    final local = native.addEvent(
      calendarId: '1',
      title: 'Gone locally',
      startMs: utcMs(2025, 12, 24, 10),
      endMs: utcMs(2025, 12, 24, 11),
    );
    await sync.sync();
    var rows = await allEvents(env);
    expect(rows, hasLength(2));

    // Remote delete.
    native.events.remove(remote);
    var r = await sync.sync();
    expect(r.deleted, 1);
    rows = await allEvents(env);
    expect(rows.single.title, 'Gone locally');

    // Local delete.
    await env.calendar.deleteEvent(rows.single.id, who: 'user');
    r = await sync.sync();
    expect(r.pushedDeleted, 1);
    expect(native.events.containsKey(local), isFalse);
    expect(await allEvents(env), isEmpty);
  });

  test('overnight and multi-day events keep their span', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Night',
      startMs: utcMs(2025, 12, 23, 22),
      endMs: utcMs(2025, 12, 24, 2),
    );
    native.addEvent(
      calendarId: '1',
      title: 'Three days',
      allDay: true,
      startMs: utcMs(2025, 12, 26),
      endMs: utcMs(2025, 12, 29),
    );
    await sync.sync();
    final rows = await allEvents(env);
    final night = rows.firstWhere((e) => e.title == 'Night');
    expect(night.day, '2025-12-23');
    expect(night.startMinutes, 1320);
    expect(night.endMinutes, 1560);
    final three = rows.firstWhere((e) => e.title == 'Three days');
    expect(three.day, '2025-12-26');
    expect(three.endMinutes, 4320);
  });

  test('moving an event between calendars deletes and recreates it', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    final row = (await allEvents(env)).single;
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
    expect(r.moved, 1);
    expect(native.deletes, contains(id));
    expect(native.events[id], isNull);
    final moved = native.events.values.singleWhere((e) => e.title == 'Dentist');
    expect(moved.calendarId, '2');
    final after = (await allEvents(env)).single;
    expect(after.source, '2');
    expect(after.externalId, isNot(row.externalId));
  });

  test('denied permission does nothing', () async {
    native.permission = 'denied';
    native.addEvent(
      calendarId: '1',
      title: 'Hidden',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    final r = await sync.sync();
    expect(r.permission, 'denied');
    expect(await allEvents(env), isEmpty);
  });
}
