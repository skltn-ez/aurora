import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

/// Every setting that can make a run write is on: both ways, a chosen
/// selection, copies between calendars, a home calendar, a timed task to
/// mirror and a local event Aurora would push.
Future<FakeCalendarNative> _seed(Env env) async {
  final native = FakeCalendarNative([
    native0('1', 'Study'),
    native0('2', 'Personal'),
  ]);
  native.addEvent(
    calendarId: '1',
    title: 'Dentist',
    startMs: utcMs(2025, 12, 23, 10),
    endMs: utcMs(2025, 12, 23, 11),
  );
  await env.settings.setString(SettingKeys.calendarSyncWay, 'both');
  await env.settings.setBool(SettingKeys.calendarSyncBetween, true);
  await env.settings.setString(calendarSelectionKey, jsonEncode(['1', '2']));
  await env.settings.setString(SettingKeys.calendarHome, '1');
  await env.tasks.createTask(
    title: 'Call mum',
    day: '2025-12-23',
    timeMinutes: 15 * 60,
  );
  await env.calendar.upsertEvent(
    title: 'Aurora only',
    day: '2025-12-23',
    startMinutes: 12 * 60,
    endMinutes: 13 * 60,
    source: '1',
  );
  return native;
}

NativeCalendar native0(String id, String name) => NativeCalendar(
  id: id,
  accountName: 'test',
  accountType: 'test',
  displayName: name,
  color: null,
  writable: true,
  primary: id == '1',
);

void main() {
  late Env env;

  setUp(() => env = Env());
  tearDown(() => env.close());

  test('writing off, with every setting on, makes no native write', () async {
    final native = await _seed(env);
    final sync = CalendarSync(
      db: env.db,
      ctx: env.ctx,
      native: native,
      allowWrites: false,
    );

    final report = await sync.sync();

    expect(report.mode, 'read');
    expect(native.writeCalls, 0);
    expect(native.inserts, isEmpty);
    expect(native.updates, isEmpty);
    expect(native.deletes, isEmpty);
    // The read still happens: the provider's event reaches Aurora.
    final titles = (await env.db.select(env.db.calendarEvents).get()).map(
      (e) => e.title,
    );
    expect(titles, contains('Dentist'));
  });

  test(
    'the same setup with writing on does write, so the test has teeth',
    () async {
      final native = await _seed(env);
      final sync = CalendarSync(db: env.db, ctx: env.ctx, native: native);

      final report = await sync.sync();

      expect(report.mode, 'both');
      expect(native.writeCalls, greaterThan(0));
    },
  );

  test(
    'a write through the guard throws and reaches the provider never',
    () async {
      final native = await _seed(env);
      final guarded = ReadOnlyCalendarNative(native);

      expect(() => guarded.deleteEvent(100), throwsStateError);
      expect(
        () => guarded.updateEvent(
          100,
          const EventWrite(
            calendarId: '1',
            title: 'x',
            allDay: false,
            startMs: 0,
            endMs: 1,
          ),
        ),
        throwsStateError,
      );
      expect(native.writeCalls, 0);
      // Reads still pass through.
      expect(await guarded.listCalendars(), hasLength(2));
    },
  );

  test('the sync handle is guarded when writing is off', () async {
    final native = await _seed(env);
    final sync = CalendarSync(
      db: env.db,
      ctx: env.ctx,
      native: native,
      allowWrites: false,
    );
    expect(sync.allowWrites, isFalse);
    expect(sync.native, isA<ReadOnlyCalendarNative>());
  });
}
