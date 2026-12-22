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
    await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
    await chooseCalendars(env, ['1', '2'], home: '1');
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  test('copies between calendars, then stable across runs', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    final r1 = await sync.sync();
    expect(r1.copiesAdded, 1);

    // Two provider events, two DB rows (original + marked copy).
    expect(native.events, hasLength(2));
    var rows = await allEvents(env);
    expect(rows, hasLength(2));
    final copy = rows.firstWhere((e) => e.externalId!.startsWith('x|'));
    expect(copy.source, '2');
    final copyProvider = native.events.values.singleWhere(
      (e) => e.calendarId == '2',
    );
    expect(copyProvider.description, contains('[aurora:copy'));
    expect(copyProvider.description, contains('i|'));

    // Repeated runs: no duplicates, no loops, no change-log flood.
    final logs = await changeLogCount(env);
    for (var i = 0; i < 4; i++) {
      final r = await sync.sync();
      expect(r.copiesAdded, 0);
      expect(r.copiesUpdated, 0);
      expect(r.copiesRemoved, 0);
    }
    expect(native.events, hasLength(2));
    expect(await allEvents(env), hasLength(2));
    expect(await changeLogCount(env), logs);
  });

  test('editing the copy on the other side updates the original', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();

    final copyProvider = native.events.values.singleWhere(
      (e) => e.calendarId == '2',
    );
    copyProvider.title = 'Dentist (outlook)';
    final r = await sync.sync();
    expect(r.copiesUpdated, 1);

    final orig = (await allEvents(env))
        .firstWhere((e) => e.externalId!.startsWith('i|'));
    expect(orig.title, 'Dentist (outlook)');

    // Stable again afterwards.
    final r2 = await sync.sync();
    expect(r2.copiesUpdated, 0);
    expect(native.events, hasLength(2));
  });

  test('editing the copy time and day updates the original', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();

    final copyProvider = native.events.values.singleWhere(
      (e) => e.calendarId == '2',
    );
    copyProvider.startMs = utcMs(2025, 12, 24, 9);
    copyProvider.endMs = utcMs(2025, 12, 24, 10);
    final r = await sync.sync();
    expect(r.copiesUpdated, 1);

    final orig = (await allEvents(env))
        .firstWhere((e) => e.externalId!.startsWith('i|'));
    expect(orig.day, '2025-12-24');
    expect(orig.startMinutes, 540);
    expect(orig.endMinutes, 600);
    // The original's provider event moved too, so both sides match.
    final origProvider = native.events.values.singleWhere(
      (e) => e.calendarId == '1',
    );
    expect(origProvider.startMs, utcMs(2025, 12, 24, 9));

    final r2 = await sync.sync();
    expect(r2.copiesUpdated, 0);
    expect(native.events, hasLength(2));
  });

  test('deleting the copy keeps it deleted and leaves the original', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    expect(native.events, hasLength(2));

    final copyId = native.events.values
        .singleWhere((e) => e.calendarId == '2')
        .id;
    native.events.remove(copyId);
    final r1 = await sync.sync();
    expect(r1.deleted, 1);
    expect(r1.copiesAdded, 0);
    expect(native.events, hasLength(1));
    expect(
      (await allEvents(env)).where((e) => e.externalId!.startsWith('x|')),
      isEmpty,
    );

    // The deletion sticks: the copy is not recreated while the original
    // is unchanged, and the original event is untouched.
    final r2 = await sync.sync();
    expect(r2.copiesAdded, 0);
    expect(native.events, hasLength(1));
    final orig = (await allEvents(env)).single;
    expect(orig.title, 'Dentist');

    // Editing the original brings the copy back.
    native.events.values.single.title = 'Dentist (moved)';
    final r3 = await sync.sync();
    expect(r3.copiesAdded, 1);
    expect(native.events, hasLength(2));
  });

  test('deleting the original removes the copy on both sides', () async {
    final origId = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    expect(native.events, hasLength(2));

    // Remote delete of the original.
    native.events.remove(origId);
    final r = await sync.sync();
    expect(r.deleted, 1);
    expect(r.copiesRemoved, 1);
    expect(native.events, isEmpty);
    expect(await allEvents(env), isEmpty);
  });

  test('survives losing the local database without duplicating', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await sync.sync();
    expect(native.events, hasLength(2));
    final insertsBefore = native.inserts.length;

    // Fresh database: everything is pulled again from the provider.
    final env2 = Env();
    addTearDown(env2.close);
    final sync2 = syncOf(env2, native);
    final r = await sync2.sync();
    expect(r.added, 2); // original row + copy row
    expect(r.copiesAdded, 0);
    // No new provider events were created.
    expect(native.events, hasLength(2));
    expect(native.inserts.length, insertsBefore);
    final rows = await allEvents(env2);
    expect(rows, hasLength(2));
    expect(rows.where((e) => e.externalId!.startsWith('x|')), hasLength(1));
  });

  test('copies never happen into read-only calendars', () async {
    native.calendars[1] = native.cal('2', writable: false);
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    final r = await sync.sync();
    expect(r.copiesAdded, 0);
    expect(native.events, hasLength(1));
  });
}
