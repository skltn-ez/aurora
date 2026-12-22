import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/shell/ports/calendars_port.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/ui/settings/settings_services.dart';

import '../data/helpers.dart';
import '../platform/calendar/helpers.dart';

/// A permission source the test can change: granted, refused, or taken away.
class _FakePermission implements CalendarPermissionSource {
  String state = 'granted';
  String answer = 'granted';
  int settingsOpened = 0;

  @override
  Future<String> current() async => state;

  @override
  Future<String> request() async {
    state = answer;
    return answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// A calendar of a Google account, as Android reports it.
NativeCalendar _google(
  String id, {
  String name = 'Calendar',
  bool primary = false,
  bool writable = true,
  bool visible = true,
}) => NativeCalendar(
  id: id,
  accountName: 'me@example.com',
  accountType: 'com.google',
  displayName: name,
  color: null,
  writable: writable,
  primary: primary,
  visible: visible,
);

void main() {
  late Env env;
  late FakeCalendarNative native;
  late CalendarSync sync;
  late _FakePermission permission;
  late AuroraCalendarsPort port;

  setUp(() {
    env = Env();
    native = FakeCalendarNative([
      _google('1', name: 'Work', primary: true),
      _google('2', name: 'Holidays', writable: false),
      _google('3', name: 'Hidden', visible: false),
      NativeCalendar(
        id: '9',
        accountName: 'This phone',
        accountType: 'LOCAL',
        displayName: 'Phone',
        color: null,
        writable: true,
        primary: true,
        visible: true,
      ),
    ]);
    permission = _FakePermission();
    sync = syncOf(env, native);
    port = AuroraCalendarsPort(
      db: env.db,
      ctx: env.ctx,
      sync: sync,
      permissions: CalendarPermissions(permission),
    );
  });

  tearDown(() => env.close());

  Future<String?> stored(String key) => env.settings.getString(key);

  test(
    'with no Google account on the phone, Google stays not connected',
    () async {
      native.calendars.removeWhere((c) => c.accountType == 'com.google');

      expect(await port.accountsOf('google'), isEmpty);
      expect(
        await port.connect('google', way: 'both', selected: {'1'}),
        isFalse,
      );
      final CalendarPaneState s = await port.watchPane().first;
      expect(s.connected, isEmpty);
      expect(await stored(ShellKeys.calendarConnected), isNull);
    },
  );

  test(
    'connecting Google saves the chosen calendars and the primary as home',
    () async {
      final List<CalendarChoice> mine = await port.accountsOf('google');
      expect(mine.map((c) => c.id), [
        '1',
        '3',
        '2',
      ], reason: 'primary first, then by name');

      final bool ok = await port.connect(
        'google',
        way: 'both',
        selected: {'1', '2', '3'},
        home: null,
      );

      expect(ok, isTrue);
      final CalendarPaneState s = await port.watchPane().first;
      expect(s.connected, ['google']);
      expect(s.way, 'both');
      expect(s.home, '1', reason: 'the primary writable calendar is home');
      expect(
        (jsonDecode((await stored(calendarSelectionKey))!) as List).toSet(),
        {'1', '2', '3'},
      );
      expect(await stored(SettingKeys.calendarHome), '1');
    },
  );

  test('read only connects with no home asked and writes nothing', () async {
    final bool ok = await port.connect(
      'google',
      way: 'read',
      selected: {'1'},
      home: '2',
    );

    expect(ok, isTrue);
    expect(await stored(SettingKeys.calendarSyncWay), 'read');
    expect(await stored(SettingKeys.calendarHome), anyOf(isNull, ''));
    expect(native.inserts, isEmpty);
    expect(native.updates, isEmpty);
    expect(native.deletes, isEmpty);
  });

  test('a refused permission connects nothing and says so', () async {
    permission.answer = 'denied';

    expect(await port.requestAccess(), CalendarAccessResult.refused);
    expect(await port.connect('google', way: 'both', selected: {'1'}), isFalse);
    final CalendarPaneState s = await port.watchPane().first;
    expect(s.access, CalendarAccess.denied);
    expect(s.connected, isEmpty);
  });

  test(
    'access taken away later shows as not connected, without an error',
    () async {
      await port.connect('google', way: 'both', selected: {'1'});
      permission.state = 'denied';

      final CalendarPaneState s = await port.watchPane().first;

      expect(s.connected, isEmpty);
      expect(s.calendars, isEmpty);
      expect(s.access, CalendarAccess.denied);
      expect(await port.syncNow(), isFalse, reason: 'no crash, just no sync');
    },
  );

  test('turning a calendar off removes its events from Aurora only', () async {
    await port.connect('google', way: 'both', selected: {'1', '2'});
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await port.syncNow();
    expect((await allEvents(env)).where((e) => e.source == '1'), isNotEmpty);
    final int phone = native.events.length;
    final int writes = native.writeCalls;
    final int logs = await changeLogCount(env, kind: 'calendar');

    await port.setCalendarOn('1', false);

    expect((await allEvents(env)).where((e) => e.source == '1'), isEmpty);
    expect(native.events.length, phone, reason: 'the phone keeps its events');
    expect(native.writeCalls, writes, reason: 'no provider write');
    expect(await changeLogCount(env, kind: 'calendar'), logs);
    final CalendarPaneState s = await port.watchPane().first;
    expect(s.selected, {'2'});
  });

  test('disconnecting forgets the account and keeps the tasks', () async {
    await port.connect('google', way: 'both', selected: {'1', '2'});
    native.addEvent(
      calendarId: '1',
      title: 'Dentist',
      startMs: utcMs(2025, 12, 23, 10),
      endMs: utcMs(2025, 12, 23, 11),
      timeZone: 'Europe/London',
    );
    await port.syncNow();
    await env.tasks.createTask(
      title: 'Call mom',
      day: '2025-12-23',
      timeMinutes: 600,
    );
    final int tasks = (await env.db.select(env.db.tasks).get()).length;

    expect(await port.disconnect('google'), isTrue);

    final CalendarPaneState s = await port.watchPane().first;
    expect(s.connected, isEmpty);
    expect(s.selected, isEmpty);
    expect((await allEvents(env)).where((e) => e.source == '1'), isEmpty);
    expect((await env.db.select(env.db.tasks).get()).length, tasks);
    expect(await stored(SettingKeys.calendarHome), '');
  });

  test(
    'a failed sync says so and keeps the time of the last good one',
    () async {
      await port.connect('google', way: 'both', selected: {'1'});
      final CalendarPaneState good = await port.watchPane().first;
      expect(good.lastGoodSync, isNotNull);
      expect(good.syncFailed, isFalse);

      await env.tasks.createTask(
        title: 'Call mom',
        day: '2025-12-23',
        timeMinutes: 600,
      );
      native.failOnWrite = native.writeCalls + 1;
      expect(await port.syncNow(), isFalse);

      final CalendarPaneState failed = await port.watchPane().first;
      expect(failed.syncFailed, isTrue);
      expect(failed.lastGoodSync, good.lastGoodSync);

      native.failOnWrite = null;
      expect(await port.syncNow(), isTrue);
      final CalendarPaneState recovered = await port.watchPane().first;
      expect(recovered.syncFailed, isFalse);
    },
  );

  test('a home calendar must be chosen and writable', () async {
    await port.connect('google', way: 'both', selected: {'1'});

    await port.setHome('2'); // read only and not chosen
    expect(await stored(SettingKeys.calendarHome), '1');

    await port.setCalendarOn('2', true);
    await port.setHome('2'); // chosen but read only
    expect(await stored(SettingKeys.calendarHome), '1');
  });

  test('turning on "Both ways" makes sure a home is chosen', () async {
    await port.connect('google', way: 'read', selected: {'1'});
    expect(await stored(SettingKeys.calendarHome), anyOf(isNull, ''));

    await port.setWay('both');

    expect(await stored(SettingKeys.calendarSyncWay), 'both');
    expect(await stored(SettingKeys.calendarHome), '1');
  });

  test('a calendar the phone hides is listed, and is off by default', () async {
    final List<CalendarChoice> mine = await port.accountsOf('google');
    final CalendarChoice hidden = mine.singleWhere((c) => c.id == '3');
    expect(hidden.visible, isFalse);
  });
}
