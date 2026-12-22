import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// Turning a calendar off forgets it in Aurora only. The phone is not written
// to, no change-log row is written, tasks stay, and the next sync does not
// delete anything on the phone because a sync record lost its row.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([
      native.cal('1', name: 'Google', account: 'me@example.com'),
      native.cal('2', name: 'Phone'),
    ]);
    await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
    await chooseCalendars(env, ['1', '2'], home: '1');
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  int writes() =>
      native.inserts.length + native.updates.length + native.deletes.length;

  test(
    'forgetting a calendar removes its events and copies from Aurora only',
    () async {
      native.addEvent(
        calendarId: '1',
        title: 'Dentist',
        startMs: utcMs(2025, 12, 23, 10),
        endMs: utcMs(2025, 12, 23, 11),
        timeZone: 'Europe/London',
      );
      native.addEvent(
        calendarId: '2',
        title: 'Gym',
        startMs: utcMs(2025, 12, 24, 7),
        endMs: utcMs(2025, 12, 24, 8),
        timeZone: 'Europe/London',
      );
      await sync.sync();
      expect(
        (await allEvents(env))
            .where((e) => e.source == '2' && e.externalId!.startsWith('x|')),
        isNotEmpty,
        reason: 'the dentist is copied into calendar 2 first',
      );
      await env.tasks.createTask(
        title: 'Call mom',
        day: '2025-12-23',
        timeMinutes: 600,
      );
      await sync.sync();

      final int phoneEvents = native.events.length;
      final int before = writes();
      final int logs = await changeLogCount(env, kind: 'calendar');
      final int tasksBefore = (await env.db.select(env.db.tasks).get()).length;

      // The port unselects the calendar before it forgets it.
      await chooseCalendars(env, ['2']);
      await sync.forgetCalendars({'1'});

      expect(writes(), before, reason: 'nothing is written to the phone');
      expect(native.events.length, phoneEvents, reason: 'phone events stay');
      expect((await allEvents(env)).map((e) => e.title).toSet(), {
        'Gym',
      }, reason: 'calendar 1, its mirror and the copy are gone from Aurora');
      expect(
        await changeLogCount(env, kind: 'calendar'),
        logs,
        reason: 'no change-log row for each event',
      );
      expect(
        (await env.db.select(env.db.tasks).get()).length,
        tasksBefore,
        reason: 'the tasks stay',
      );

      final Map<String, dynamic> state = jsonDecode(
        (await env.settings.getString('calendarSyncState'))!,
      ) as Map<String, dynamic>;
      expect(
        state.keys.where((k) => k.contains('|1|')),
        isEmpty,
        reason: 'no sync record refers to calendar 1',
      );
    },
  );

  test('a sync after forgetting deletes nothing on the phone', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await sync.sync();
    // The port unselects the calendar before it forgets it.
    await chooseCalendars(env, ['2']);
    await sync.forgetCalendars({'1'});
    final int before = writes();

    final CalendarSyncReport r = await sync.sync();

    expect(r.errors, isEmpty);
    expect(writes(), before, reason: 'the phone copy is left alone');
    expect(native.deletes, isEmpty);
  });
}
