import 'package:aurora/agent/checkins/checkin_app_open.dart';
import 'package:aurora/agent/checkins/checkin_scheduler.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/steps/steps.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:aurora/shell/ports/updates_port.dart';
import 'package:aurora/shell/services.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:flutter_test/flutter_test.dart';

import '../platform/calendar/helpers.dart';
import '../platform/steps/helpers.dart';
import 'support.dart';

/// Counts how often the steps sensor is asked, which a sync always does.
class CountingSteps extends FakeStepsNative {
  int asked = 0;

  @override
  Future<bool> hasSensor() {
    asked++;
    return super.hasSensor();
  }
}

/// A calendar the phone refuses to read.
class _BrokenCalendar extends FakeCalendarNative {
  _BrokenCalendar() : super(const <NativeCalendar>[]);

  @override
  Future<List<NativeCalendar>> listCalendars() =>
      throw StateError('unreadable');
}

AuroraServices _services(
  Env data, {
  FakeStepsNative? native,
  FakeCalendarNative? calendar,
  List<String>? zones,
  void Function()? onZoneChanged,
}) {
  final queue = zones ?? <String>[];
  return AuroraServices(
    db: data.db,
    ctx: data.ctx,
    updates: AuroraUpdatesPort(),
    reminders: ReminderSync(db: data.db, ctx: data.ctx, gateway: FakeGateway()),
    timers: TimerSync(db: data.db, ctx: data.ctx, gateway: FakeTimerGateway()),
    calendar: CalendarSync(
      db: data.db,
      ctx: data.ctx,
      native: calendar ?? FakeCalendarNative(const <NativeCalendar>[]),
    ),
    steps: StepsSync(
      db: data.db,
      ctx: data.ctx,
      native: native ?? (FakeStepsNative()..sensor = false),
    ),
    scheduler: CheckInScheduler(host: FakeJobHost()),
    permissions: FakePermissions(),
    createUpdates: () async => throw StateError('no update check in tests'),
    deviceZone: () async => queue.isEmpty ? null : queue.removeAt(0),
    onZoneChanged: onZoneChanged,
  );
}

void main() {
  test('a cold start syncs steps and records the app open', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    await data.habits.createHabit(
      name: 'Walk',
      kind: 'count',
      goal: 8000,
      unit: 'steps',
      auto: true,
    );
    final CountingSteps native = CountingSteps()..sensor = false;
    final AuroraServices services = _services(data, native: native);

    await services.start();

    expect(native.asked, greaterThan(0));
    expect(await readLastAppOpen(data.db, data.ctx.now()), isNotNull);
    await services.dispose();
  });

  test('a time zone change asks for a new environment, once', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    int asked = 0;
    final AuroraServices services = _services(
      data,
      zones: <String>['Europe/Berlin', 'Asia/Karachi'],
      onZoneChanged: () => asked++,
    );

    await services.checkTimeZone();
    expect(asked, 0, reason: 'the first zone is only recorded');
    await services.checkTimeZone();
    expect(asked, 1);
  });

  test('a failed background sync is never the last good one', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    await data.settings.setString(ShellKeys.calendarConnected, 'google');
    final AuroraServices services = _services(
      data,
      calendar: _BrokenCalendar(),
    );

    try {
      await services.syncCalendar(force: true);
    } catch (_) {
      // The app's guard swallows this; only the saved state matters here.
    }

    expect(await data.settings.getString(ShellKeys.calendarLastSync), isNull);
    expect(await data.settings.getString(ShellKeys.calendarSyncFailed), 'true');
  });

  test('dispose can be called twice', () async {
    final ShellEnv env = buildShellEnv(shellEnvData());

    await env.dispose();
    await env.dispose();
  });
}
