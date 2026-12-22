import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// "Every calendar" is what you get when nothing is chosen, and it is never
// written to: holidays, birthdays and the user's work calendar would all be
// touched. Writing (mirrors, copies, new events) needs a chosen calendar, and
// mirrors need a chosen home calendar.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
    sync = syncOf(env, native);
  });

  tearDown(() => env.close());

  test('with no calendar chosen, sync reads and never writes', () async {
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );

    final r = await sync.sync();
    expect(r.mode, 'read');
    expect(r.added, 1, reason: 'the event is still read');
    expect(r.copiesAdded, 0);
    expect(r.tasksPushed, 0);
    expect(native.inserts, isEmpty);
    expect(native.updates, isEmpty);
    expect(native.deletes, isEmpty);
  });

  test(
    'a chosen selection without a chosen home gets no task mirrors',
    () async {
      await env.settings.setString(calendarSelectionKey, '["1","2"]');
      await env.tasks.createTask(
        title: 'Call mom',
        day: '2025-12-23',
        timeMinutes: 600,
      );

      final r = await sync.sync();
      expect(r.mode, 'both');
      expect(r.tasksPushed, 0);
      expect(native.inserts, isEmpty);
    },
  );

  test('with nothing chosen, hidden calendars are not read either', () async {
    native.calendars
      ..clear()
      ..addAll([
        native.cal('1'),
        NativeCalendar(
          id: '3',
          accountName: 'test',
          accountType: 'test',
          displayName: 'Hidden',
          color: null,
          writable: true,
          primary: false,
          visible: false,
        ),
      ]);
    native.addEvent(
      calendarId: '1',
      title: 'Shown',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    native.addEvent(
      calendarId: '3',
      title: 'Hidden one',
      startMs: utcMs(2025, 12, 23, 12),
      endMs: utcMs(2025, 12, 23, 13),
      timeZone: 'Europe/London',
    );

    await sync.sync();

    expect((await allEvents(env)).map((e) => e.title), ['Shown']);
  });

  test('with a chosen home, the mirror goes there', () async {
    await env.settings.setString(calendarSelectionKey, '["1","2"]');
    await env.settings.setString(SettingKeys.calendarHome, '2');
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );

    final r = await sync.sync();
    expect(r.tasksPushed, 1);
    expect(native.inserts.single.calendarId, '2');
  });
}
