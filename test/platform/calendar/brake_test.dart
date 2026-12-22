import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

// A run may delete at most five provider events that are not task mirrors.
// A larger batch is almost always a bug or a wiped calendar, so the run
// deletes nothing and reports the count. A calendar that suddenly returns no
// events while Aurora knows more than three there is a failed read.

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

  List<int> seed(int count) => [
    for (var i = 0; i < count; i++)
      native.addEvent(
        calendarId: '1',
        title: 'Event $i',
        startMs: utcMs(2025, 12, 23, 8 + i),
        endMs: utcMs(2025, 12, 23, 8 + i, 30),
        timeZone: 'Europe/London',
      ),
  ];

  test(
    'more than five deletes in one run deletes none and reports them',
    () async {
      final ids = seed(6);
      await sync.sync();
      for (final row in await allEvents(env)) {
        await env.calendar.deleteEvent(row.id, who: 'user');
      }

      final r = await sync.sync();
      expect(r.held, 6);
      expect(r.pushedDeleted, 0);
      expect(native.deletes, isEmpty);
      expect(native.events.keys, containsAll(ids));
    },
  );

  test('five deletes in one run are all carried out', () async {
    final ids = seed(5);
    await sync.sync();
    for (final row in await allEvents(env)) {
      await env.calendar.deleteEvent(row.id, who: 'user');
    }

    final r = await sync.sync();
    expect(r.held, 0);
    expect(r.pushedDeleted, 5);
    expect(native.events.keys.where(ids.contains), isEmpty);
  });

  test('a calendar that suddenly returns nothing is a failed read', () async {
    seed(4);
    await sync.sync();
    expect(await allEvents(env), hasLength(4));

    // The provider lost the calendar's events (a sync glitch, say).
    native.events.clear();
    final r = await sync.sync();
    expect(r.errors.single, contains('no events'));
    expect(r.deleted, 0);
    expect(await allEvents(env), hasLength(4));
  });

  test(
    'an empty calendar Aurora knows little about is not a failed read',
    () async {
      seed(3);
      await sync.sync();
      native.events.clear();
      final r = await sync.sync();
      expect(r.errors, isEmpty);
      expect(r.deleted, 3);
    },
  );
}
