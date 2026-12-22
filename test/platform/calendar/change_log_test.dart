import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// Events that are only pulled in are not history. The user's own edits and
// deletes in Aurora are, and Undo can take them back. After an undo the next
// sync puts the event back in the calendar. Undo never changes a provider
// event that changed since Aurora last wrote it.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.add(native.cal('1'));
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1']));
    await env.settings.setString(SettingKeys.calendarHome, '1');
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  Future<String> latestUserChangeId() async {
    final rows =
        await (env.db.select(env.db.changeLogs)
              ..where((c) => c.kind.equals('calendar'))
              ..where((c) => c.who.equals('user'))
              ..orderBy([(c) => OrderingTerm.desc(c.seq)]))
            .get();
    return rows.first.id;
  }

  test('events only pulled in leave no change-log rows', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await sync.sync();
    expect(await changeLogCount(env, kind: 'calendar'), 0);

    // A remote edit and a remote delete pulled later are not history either.
    native.eventOf(native.events.keys.single)!.title = 'Dentist (phone)';
    await sync.sync();
    native.events.clear();
    await sync.sync();
    expect(await changeLogCount(env, kind: 'calendar'), 0);
    expect(await allEvents(env), isEmpty);
  });

  test('a delete made in Aurora is logged, undone, and the next sync puts '
      'the event back', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await sync.sync();
    final row = (await allEvents(env)).single;

    await env.calendar.deleteEvent(row.id, who: 'user');
    final changeId = await latestUserChangeId();
    await sync.sync();
    expect(native.events.containsKey(id), isFalse);

    final undo = await env.history.undo(changeId);
    expect(undo, isA<UndoApplied>());
    expect(await allEvents(env), hasLength(1));

    final r = await sync.sync();
    expect(r.errors, isEmpty);
    expect(
      native.events.values.where((e) => e.title == 'Dentist'),
      hasLength(1),
    );
    final back = native.events.values.singleWhere((e) => e.title == 'Dentist');
    expect(back.startMs, utcMs(2025, 12, 23, 10));
    // And it stays back: a further sync is quiet.
    final logs = await changeLogCount(env, kind: 'calendar');
    final again = await sync.sync();
    expect(again.pushedDeleted, 0);
    expect(again.deleted, 0);
    expect(native.events, hasLength(1));
    expect(await changeLogCount(env, kind: 'calendar'), logs);
  });

  test('an undo does not change a calendar event that changed since Aurora '
      'last wrote it', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await sync.sync();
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
    final changeId = await latestUserChangeId();
    await sync.sync();
    expect(native.eventOf(id)!.title, 'My dentist');

    // The phone changes the event; the next sync pulls it in unlogged.
    native.eventOf(id)!.title = 'Dentist (phone)';
    await sync.sync();

    final undo = await env.history.undo(changeId);
    expect(undo, isA<UndoConflict>());
    expect(native.eventOf(id)!.title, 'Dentist (phone)');
    expect((await allEvents(env)).single.title, 'Dentist (phone)');
  });
}
