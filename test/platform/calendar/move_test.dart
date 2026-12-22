import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// Moving an event to another calendar must never lose it: the copy is
// inserted first, the old event deleted second, and a failed delete removes
// the copy again.

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;
  late int oldId;

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setString(calendarSelectionKey, '["1","2"]');
    await env.settings.setString(SettingKeys.calendarHome, '1');
    sync = syncOf(env, native);
    oldId = native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      description: 'Bring the forms',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    native.eventOf(oldId)!
      ..location = 'Clinic, 2 High St'
      ..reminders = [15, 60];
    await sync.sync();
  });

  tearDown(() => env.close());

  Future<void> moveDentistTo(String calendarId) async {
    final row = (await allEvents(env)).single;
    await env.calendar.upsertEvent(
      id: row.id,
      title: row.title,
      day: row.day,
      startMinutes: row.startMinutes,
      endMinutes: row.endMinutes,
      allDay: row.allDay,
      timeZone: row.timeZone,
      source: calendarId,
      externalId: row.externalId,
      who: 'user',
    );
  }

  test('a copy that fails to insert leaves the event where it was', () async {
    await moveDentistTo('2');
    // Write 1 is the insert of the copy, write 2 is the delete of the old
    // event. Failing write 2 is the case that lost the event before.
    native.failOnWrite = 2;
    final r = await sync.sync();

    expect(r.errors, isNotEmpty);
    expect(r.moved, 0);
    // Nothing was lost and nothing was duplicated: one event, still in 1.
    expect(
      native.events.values.where((e) => e.title == 'Dentist'),
      hasLength(1),
    );
    expect(native.eventOf(oldId), isNotNull);
    expect(native.eventOf(oldId)!.calendarId, '1');
    expect((await allEvents(env)).single.source, '1');
  });

  test('a move carries location, description and reminders across', () async {
    await moveDentistTo('2');
    final r = await sync.sync();
    expect(r.moved, 1);
    expect(native.eventOf(oldId), isNull);
    final moved = native.events.values.singleWhere((e) => e.title == 'Dentist');
    expect(moved.calendarId, '2');
    expect(moved.location, 'Clinic, 2 High St');
    expect(moved.description, 'Bring the forms');
    expect(moved.reminders, [15, 60]);
    expect(moved.timeZone, 'Europe/London');
  });

  test('an event with guests is not moved and the row is put back', () async {
    native.eventOf(oldId)!.guests = true;
    await moveDentistTo('2');
    final r = await sync.sync();
    expect(r.moved, 0);
    expect(r.errors.single, contains('guests'));
    expect(native.eventOf(oldId)!.calendarId, '1');
    expect(native.inserts, isEmpty);
    expect((await allEvents(env)).single.source, '1');
  });
}
