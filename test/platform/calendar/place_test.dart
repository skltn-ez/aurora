import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/ui/today/event_details.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// Places: the calendar's follows every sync, the user's stays in Aurora.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.add(native.cal('1', name: 'Study'));
    await chooseCalendars(env, ['1']);
    sync = CalendarSync(
      db: env.db,
      ctx: env.ctx,
      native: native,
      allowWrites: false,
    );
  });

  tearDown(() => env.close());

  int workshop(int day) => native.addEvent(
    calendarId: '1',
    title: 'Workshop',
    startMs: utcMs(2025, 12, day, 9),
    endMs: utcMs(2025, 12, day, 10),
  );

  Future<CalendarEvent> onDay(int day) async =>
      (await allEvents(env)).singleWhere((e) => e.day == '2025-12-$day');

  test("the calendar's place comes in and follows a change", () async {
    final id = workshop(23);
    native.events[id]!.location = ' Room 4 ';
    await sync.sync();
    expect((await onDay(23)).location, 'Room 4');
    final int log = await changeLogCount(env, kind: 'calendar');

    native.events[id]!.location = 'Room 5';
    await sync.sync();
    expect((await onDay(23)).location, 'Room 5');

    native.events[id]!.location = null;
    await sync.sync();
    expect((await onDay(23)).location, isNull);
    expect(await changeLogCount(env, kind: 'calendar'), log);
  });

  test('a typed place survives a sync, a moved event and no write', () async {
    final id = workshop(23);
    native.events[id]!.location = 'Room 4';
    await sync.sync();
    await env.calendar.setOwnLocation((await onDay(23)).id, ' Lab 2 ');
    await sync.sync();
    native.events[id]!.title = 'Workshop, moved';
    await sync.sync();

    final CalendarEvent row = await onDay(23);
    expect(row.title, 'Workshop, moved');
    expect(row.ownLocation, 'Lab 2');
    expect(row.location, 'Room 4');
    expect(env.calendar.mergedItemsOf([row]).single.location, 'Lab 2');
    expect(native.writeCalls, 0);
  });

  test('a place for one event leaves the others alone', () async {
    workshop(23);
    workshop(24);
    await sync.sync();
    expect(await env.calendar.sameTitleCount((await onDay(23)).id), 2);
    await env.calendar.setOwnLocation((await onDay(23)).id, 'Lab 2');
    workshop(25);
    await sync.sync();
    expect((await onDay(24)).ownLocation, isNull);
    expect((await onDay(25)).ownLocation, isNull);
  });

  test('a place for all reaches later events, and one Undo', () async {
    workshop(23);
    workshop(24);
    await sync.sync();
    final String id = (await onDay(23)).id;
    await env.calendar.setOwnLocation(id, 'Lab 2', everyOne: true);
    workshop(25);
    await sync.sync();
    expect((await onDay(24)).ownLocation, 'Lab 2');
    expect((await onDay(25)).ownLocation, 'Lab 2');

    await env.calendar.setOwnLocation(id, null, everyOne: true);
    expect((await allEvents(env)).map((e) => e.ownLocation), [
      null,
      null,
      null,
    ]);
    await env.history.undoLatest();
    expect((await allEvents(env)).map((e) => e.ownLocation), [
      'Lab 2',
      'Lab 2',
      'Lab 2',
    ]);
  });

  test('notes and repeats are read from the phone', () async {
    final id = native.addEvent(
      calendarId: '1',
      title: 'Workshop',
      description: '<p>Bring a <b>laptop</b> &amp; charger</p>',
      startMs: utcMs(2025, 12, 23, 9),
      endMs: utcMs(2025, 12, 23, 10),
      rrule: 'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU',
    );
    final String key = CalendarSync.eventKey('1', id, 0);
    final EventDetails? d = await readEventDetails(native, (
      source: '1',
      externalId: key,
    ));
    expect(d?.notes, 'Bring a laptop & charger');
    expect(d?.repeats, 'Repeats every 2 weeks');
    expect(
      await readEventDetails(native, (source: '2', externalId: key)),
      isNull,
    );
    expect(plainNotes('[aurora:copy i|1|2|3]'), isNull);
    expect(plainNotes('5 < 6 and 7 > 2'), '5 < 6 and 7 > 2');
    expect(repeatText(null), isNull);
  });
}
