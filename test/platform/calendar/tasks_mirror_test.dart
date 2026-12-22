import 'package:drift/drift.dart' show Value;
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

  test('timed tasks are mirrored into the home calendar', () async {
    final task = await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    await env.tasks.createTask(title: 'Someday', day: '2025-12-24');

    final r1 = await sync.sync();
    expect(r1.tasksPushed, 1);
    expect(native.inserts, hasLength(1));
    final write = native.inserts.single;
    expect(write.calendarId, '1'); // first writable calendar = home
    expect(write.title, 'Call mom');
    expect(write.description, '[aurora:task ${task.id}]');
    expect(write.startMs, utcMs(2025, 12, 23, 10));
    expect(write.endMs, utcMs(2025, 12, 23, 10, 30));

    // Second run: the mirror is recognised, nothing is rewritten.
    final insertsBefore = native.inserts.length;
    final r2 = await sync.sync();
    expect(r2.tasksPushed, 0);
    expect(native.inserts.length, insertsBefore);
    expect(native.updates, isEmpty);
  });

  test('task edits update the mirror and deletion removes it', () async {
    final task = await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    await sync.sync();
    final eventId = native.events.keys.single;

    // Move the task: provider mirror follows.
    await env.tasks.updateTask(
      task.copyWith(timeMinutes: const Value(660), updatedAtUtc: ''),
    );
    final r1 = await sync.sync();
    expect(r1.tasksPushed, 1);
    final event = native.eventOf(eventId)!;
    expect(event.startMs, utcMs(2025, 12, 23, 11));
    expect(event.title, 'Call mom');

    // Delete the task: mirror goes away.
    await env.tasks.deleteTask(task.id);
    final r2 = await sync.sync();
    expect(r2.tasksRemoved, 1);
    expect(native.events, isEmpty);
  });

  test('external edits to a mirror are overwritten by the task', () async {
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    await sync.sync();
    final event = native.events.values.single;
    event.title = 'Edited elsewhere';

    final r = await sync.sync();
    expect(r.tasksPushed, 1);
    expect(native.eventOf(event.id)!.title, 'Call mom');
  });

  test('weekly mirror stays at 9:00 local across a DST change', () async {
    // America/New_York: EST (-300) until 2025-03-09 07:00 UTC, EDT (-240)
    // after the spring forward.
    final zones = StepZone([
      (DateTime.utc(2025, 1, 1), -300),
      (DateTime.utc(2025, 3, 9, 7), -240),
    ]);
    final envTz = Env(
      now: DateTime.utc(2025, 3, 3, 14),
      zone: 'America/New_York',
      zones: zones,
    );
    addTearDown(envTz.close);
    final nativeTz = FakeCalendarNative([], zones: zones);
    nativeTz.calendars.add(nativeTz.cal('1'));
    await chooseCalendars(envTz, ['1'], home: '1');
    final syncTz = syncOf(envTz, nativeTz);

    await envTz.tasks.createTask(
      title: 'Standup',
      day: '2025-03-03', // a Monday
      timeMinutes: 540, // 9:00
      repeat: 'week',
    );
    final r1 = await syncTz.sync();
    expect(r1.tasksPushed, 1);
    final write = nativeTz.inserts.single;
    expect(write.timeZone, 'America/New_York');
    expect(write.rrule, 'FREQ=WEEKLY;BYDAY=MO');
    expect(write.startMs, utcMs(2025, 3, 3, 14)); // 9:00 EST

    // A week later, past the clock change, the occurrence must still be
    // 9:00 local — now EDT, i.e. 13:00 UTC.
    envTz.clock.advance(const Duration(days: 7));
    final r2 = await syncTz.sync();
    expect(r2.tasksPushed, 0);

    final instances = await nativeTz.readEvents(
      calendarIds: ['1'],
      fromMs: utcMs(2025, 3, 10),
      toMs: utcMs(2025, 3, 17),
    );
    expect(instances, hasLength(1));
    expect(instances.single.beginMs, utcMs(2025, 3, 10, 13));
    expect(
      minuteOfDayInZone(
        DateTime.fromMillisecondsSinceEpoch(
          instances.single.beginMs,
          isUtc: true,
        ),
        'America/New_York',
        zones,
      ),
      540,
    );
  });

  test('no writable calendar means no mirrors', () async {
    native.calendars
      ..clear()
      ..add(native.cal('9', writable: false));
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    final r = await sync.sync();
    expect(r.tasksPushed, 0);
    expect(native.inserts, isEmpty);
  });
}
