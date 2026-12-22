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

  test('a sync that fails halfway reruns without duplicates', () async {
    // One user event (gets a copy), one timed task (gets a mirror) and
    // one Aurora-created event (gets pushed): three provider writes in
    // the first sync, in that order.
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
    );
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    await env.calendar.upsertEvent(
      title: 'Aurora event',
      day: '2025-12-24',
      startMinutes: 600,
      endMinutes: 660,
      source: '1',
      who: 'aurora',
    );

    // The third write — the task mirror insert — fails.
    native.failOnWrite = 3;
    final r1 = await sync.sync();
    expect(r1.errors, isNotEmpty);
    expect(native.events, hasLength(3)); // user + pushed + copy, no mirror

    native.failOnWrite = null;
    await sync.sync();
    await sync.sync();

    // Everything converged: no duplicate provider events and no
    // duplicate database rows.
    expect(native.events, hasLength(5)); // + mirror + copy of pushed event
    final rows = await allEvents(env);
    expect(rows, hasLength(4)); // user + pushed + copy + copy of pushed
    expect(rows.map((e) => e.externalId).toSet(), hasLength(rows.length));

    // A further run is completely quiet.
    final before = native.writeCalls;
    final r4 = await sync.sync();
    expect(r4.errors, isEmpty);
    expect(r4.copiesAdded, 0);
    expect(r4.copiesUpdated, 0);
    expect(r4.tasksPushed, 0);
    expect(native.writeCalls, before);
    expect(native.events, hasLength(5));
  });
}
