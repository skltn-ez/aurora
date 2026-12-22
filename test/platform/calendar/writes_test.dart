import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;

  // Ids of provider events that existed before Aurora ever ran: events
  // the user created in their own calendars. Aurora may only write to
  // events it created itself (inserts) or ones the user edited in
  // Aurora — never these.
  final userEventIds = <int>{};

  setUp(() async {
    env = Env();
    native = FakeCalendarNative([]);
    native.calendars.addAll([native.cal('1', name: 'Google'), native.cal('2')]);
    await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
    sync = syncOf(env, native);
    userEventIds
      ..clear()
      ..addAll([
        native.addEvent(
          calendarId: '1',
          title: 'Dentist',
          startMs: utcMs(2025, 12, 23, 10),
          endMs: utcMs(2025, 12, 23, 11),
        ),
        native.addEvent(
          calendarId: '2',
          title: 'Lunch',
          startMs: utcMs(2025, 12, 24, 12),
          endMs: utcMs(2025, 12, 24, 13),
        ),
      ]);
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
  });

  tearDown(() => env.close());

  Future<void> expectNoUserWrites(String phase) async {
    for (final (id, _) in native.updates) {
      expect(
        userEventIds.contains(id),
        isFalse,
        reason: '$phase: updateEvent hit user event $id',
      );
    }
    for (final id in native.deletes) {
      expect(
        userEventIds.contains(id),
        isFalse,
        reason: '$phase: deleteEvent hit user event $id',
      );
    }
  }

  test('sync bookkeeping never writes to or deletes events Aurora did not '
      'create', () async {
    await chooseCalendars(env, ['1', '2'], home: '1');
    await sync.sync();
    await expectNoUserWrites('first sync');

    for (var i = 0; i < 5; i++) {
      await sync.sync();
    }
    await expectNoUserWrites('five repeats');

    // The local database (and with it the sync state) is lost: the
    // provider is pulled again from scratch.
    final env2 = Env();
    addTearDown(env2.close);
    await env2.settings.setBool(SettingKeys.calendarSyncBetween, true);
    await syncOf(env2, native).sync();
    await expectNoUserWrites('lost database');

    // The calendar selection changes in both directions.
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1']));
    await sync.sync();
    await expectNoUserWrites('selection: only 1');
    await env.settings.setString(calendarSelectionKey, jsonEncode(['2']));
    await sync.sync();
    await expectNoUserWrites('selection: only 2');
    await env.settings.setString(calendarSelectionKey, jsonEncode(['1', '2']));
    await sync.sync();
    await expectNoUserWrites('selection: both again');

    // Switching from both to read only, then back.
    await env.settings.setString(SettingKeys.calendarSyncWay, 'read');
    final readReport = await sync.sync();
    expect(readReport.mode, 'read');
    await expectNoUserWrites('read only');
    await env.settings.setString(SettingKeys.calendarSyncWay, 'both');
    await sync.sync();
    await expectNoUserWrites('back to both');
  });
}
