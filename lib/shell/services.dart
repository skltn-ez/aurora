/// Background work the shell starts after the first frame: reminders,
/// calendar sync, steps, update checks and check-ins. Every step is guarded:
/// a failure is reported through [onError] and never stops the app.
library;

import 'dart:async';

import 'package:aurora/agent/checkins/checkin_app_open.dart';
import 'package:aurora/agent/checkins/checkin_scheduler.dart';
import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/steps/steps.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:aurora/platform/updates/updates.dart';
import 'package:aurora/shell/ports/updates_port.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/table_watch.dart';
import 'package:drift/drift.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// The one switch for writing to the phone's calendars. False for now: Aurora
/// only reads them, so no insert, update or delete reaches the provider. The
/// Calendar settings and the event sheet hide the writing choices while this
/// is false (see `calendarWritesEnabledProvider`). Set it to true to bring
/// writing back, in this one place.
const bool calendarWritesEnabled = false;

/// Builds the update controller. Tests pass a fake; the app uses the default.
typedef UpdatesFactory = Future<UpdateController> Function();

/// Reads the device's time zone identifier, such as Europe/Berlin.
typedef DeviceZone = Future<String?> Function();

/// Starts, resumes and pauses the app's background work.
final class AuroraServices {
  AuroraServices({
    required this.db,
    required this.ctx,
    required this.updates,
    this.onError,
    ReminderSync? reminders,
    TimerSync? timers,
    CalendarSync? calendar,
    StepsSync? steps,
    CheckInScheduler? scheduler,
    this.permissions = const ReminderPermissions(),
    this.createUpdates,
    DeviceZone? deviceZone,
    this.onZoneChanged,
    this.calendarEvery = const Duration(minutes: 5),
  }) : reminders = reminders ?? ReminderSync(db: db, ctx: ctx),
       timers = timers ?? TimerSync(db: db, ctx: ctx),
       calendar =
           calendar ??
           CalendarSync(
             db: db,
             ctx: ctx,
             native: MethodChannelCalendarNative(),
             allowWrites: calendarWritesEnabled,
           ),
       steps =
           steps ??
           StepsSync(db: db, ctx: ctx, native: MethodChannelStepsNative()),
       _scheduler = scheduler ?? CheckInScheduler(),

       _deviceZone = deviceZone ?? _platformZone {
    // The plugin has one response callback, installed by ReminderSync.
    // Timer body taps arrive there and are forwarded to TimerSync.
    this.reminders.onOtherResponse = this.timers.handleNotificationResponse;
  }

  final AuroraDatabase db;
  final AppClock ctx;
  final AuroraUpdatesPort updates;
  final ReminderSync reminders;
  final TimerSync timers;
  final CalendarSync calendar;
  final StepsSync steps;

  /// Called with what failed, and the error. Tests and logs read it.
  final void Function(String where, Object error)? onError;

  /// Minimum gap between calendar syncs on resume.
  final Duration calendarEvery;

  /// Called when the device's time zone changes. The shell then builds a new
  /// environment with the new zone; that environment replans reminders once
  /// when it starts. Without it, reminders are replanned here.
  final void Function()? onZoneChanged;

  final CheckInScheduler _scheduler;
  final ReminderPermissions permissions;
  final UpdatesFactory? createUpdates;
  final DeviceZone _deviceZone;

  TableWatch? _reminderWatch;
  TableWatch? _timerWatch;
  TableWatch? _calendarWatch;
  UpdateController? _controller;
  DateTime? _lastCalendarRun;
  DateTime? _calendarQuietUntil;
  bool _calendarBusy = false;

  SettingsRepository get _settings => SettingsRepository(db, ctx);

  /// Runs once after the first frame. Nothing here may block the UI.
  Future<void> start() async {
    await _guard('time zone', checkTimeZone);
    await _guard('reminders', () async {
      await reminders.initialize();
      await syncReminders();
    });
    _reminderWatch ??= TableWatch(
      db: db,
      tables: <TableInfo<Table, dynamic>>[
        db.tasks,
        db.taskCompletions,
        db.habits,
        db.habitSteps,
        db.habitEntries,
        db.bills,
        db.settings,
      ],
      onChange: () => unawaited(_guard('reminders', syncReminders)),
    )..start();
    await _guard('timers', () async {
      await timers.initialize();
      await syncTimers();
    });
    _timerWatch ??= TableWatch(
      db: db,
      tables: <TableInfo<Table, dynamic>>[db.settings],
      delay: const Duration(milliseconds: 50),
      onChange: () => unawaited(_guard('timers', syncTimers)),
    )..start();
    _calendarWatch ??= TableWatch(
      db: db,
      tables: <TableInfo<Table, dynamic>>[db.calendarEvents],
      onChange: () => unawaited(_guard('calendar', _calendarAfterChange)),
    )..start();
    await _guard('calendar', () => syncCalendar(force: true));
    await _guard('check-ins', _startCheckIns);
    await _guard('updates', _attachUpdates);
    // A cold start does what a resume does, so nothing waits for the next
    // return to the app.
    await _guard('steps', syncStepsIfHabit);
    await _guard('updates', _dailyUpdateCheck);
    await _guard('app open', () => recordAppOpen(db, ctx));
  }

  /// Runs on every return to the app.
  Future<void> resume() async {
    await _guard('time zone', checkTimeZone);
    await _guard('reminders', syncReminders);
    await _guard('timers', syncTimers);
    await _guard('calendar', () => syncCalendar());
    await _guard('steps', syncStepsIfHabit);
    await _guard('updates', _dailyUpdateCheck);
    await _guard('app open', () => recordAppOpen(db, ctx));
  }

  /// Runs when the app goes to the background.
  Future<void> pause() => _guard('app open', () => recordAppOpen(db, ctx));

  /// Stops the watchers and the update controller.
  Future<void> dispose() async {
    await _reminderWatch?.stop();
    await _timerWatch?.stop();
    await _calendarWatch?.stop();
    updates.detach();
    _controller?.dispose();
    _controller = null;
  }

  /// Plans reminders again. Asks for notification permission the first time
  /// a reminder is actually planned, never before.
  Future<void> syncReminders() async {
    final SyncReport report = await reminders.sync();
    final bool planned = report.scheduled + report.rescheduled > 0;
    if (!planned) return;
    if (await _settings.getBool(ShellKeys.notificationsAsked)) return;
    await _settings.setBool(ShellKeys.notificationsAsked, true);
    await permissions.requestNotifications();
  }

  /// Plans timer notifications again. Asks for notification permission the
  /// first time a timer is actually running or paused. [force] posts the
  /// running timers again even after their notifications were cancelled by a
  /// restore.
  Future<void> syncTimers({bool force = false}) async {
    if (force) timers.resetShown();
    final TimerSyncReport report = await timers.sync();
    final bool planned = report.shown + report.scheduled > 0;
    if (!planned) return;
    if (await _settings.getBool(ShellKeys.notificationsAsked)) return;
    await _settings.setBool(ShellKeys.notificationsAsked, true);
    await permissions.requestNotifications();
    // The countdown could not be shown before the answer.
    await timers.sync();
  }

  /// Syncs the phone calendar when the user has connected one. Returns false
  /// when nothing is connected or it ran too recently (unless [force]).
  Future<bool> syncCalendar({bool force = false}) async {
    if (!await _calendarConnected()) return false;
    final DateTime now = ctx.now();
    final DateTime? last = _lastCalendarRun;
    if (!force && last != null && now.difference(last) < calendarEvery) {
      return false;
    }
    _lastCalendarRun = now;
    _calendarBusy = true;
    try {
      final CalendarSyncReport report = await calendar.sync();
      final bool failed = report.errors.isNotEmpty;
      // The Calendar pane shows the last good sync, never a failed one.
      await _settings.setString(ShellKeys.calendarSyncFailed, '$failed');
      if (failed) return false;
      await _settings.setString(
        ShellKeys.calendarLastSync,
        now.toUtc().toIso8601String(),
      );
      return true;
    } catch (_) {
      await _settings.setString(ShellKeys.calendarSyncFailed, 'true');
      rethrow;
    } finally {
      _calendarBusy = false;
      // Writes made by the sync reach the watcher a moment later: ignore them.
      _calendarQuietUntil = ctx.now().add(const Duration(seconds: 3));
    }
  }

  Future<void> _calendarAfterChange() async {
    if (_calendarBusy) return;
    final DateTime? quiet = _calendarQuietUntil;
    if (quiet != null && ctx.now().isBefore(quiet)) return;
    await syncCalendar(force: true);
  }

  /// Steps are read on resume, but only when a steps habit exists.
  Future<void> syncStepsIfHabit() async {
    final List<Habit> habits = await db.select(db.habits).get();
    final bool hasStepHabit = habits.any(
      (Habit h) => h.kind == 'count' && h.unit == 'steps' && h.auto,
    );
    if (hasStepHabit) await steps.sync();
  }

  /// Reads the device zone. A change re-plans reminders at once.
  Future<void> checkTimeZone() async {
    final String? zone = await _deviceZone();
    if (zone == null || zone.isEmpty) return;
    final String? previous = await _settings.getString(ShellKeys.reminderZone);
    if (previous == zone) return;
    await _settings.setString(ShellKeys.reminderZone, zone);
    await _settings.setString(SettingKeys.timeZone, zone);
    if (previous == null) return;
    final void Function()? changed = onZoneChanged;
    if (changed != null) {
      changed();
    } else {
      await syncReminders();
      await syncTimers();
    }
  }

  Future<void> _startCheckIns() async {
    await _scheduler.initialize();
    await _scheduler.register();
    final CheckIns checkIns = CheckIns(
      db: db,
      ctx: ctx,
      lastAppOpen: () => readLastAppOpen(db, ctx.now()),
    );
    await checkIns.run(ctx.now());
  }

  Future<void> _attachUpdates() async {
    final UpdateController controller = await _makeController();
    _controller = controller;
    updates.attach(controller);
  }

  Future<UpdateController> _makeController() {
    final UpdatesFactory? factory = createUpdates;
    if (factory != null) return factory();
    return _defaultController();
  }

  /// The real controller. The last check time is kept in settings, and the
  /// Wi-Fi-only switch is read when each download starts.
  Future<UpdateController> _defaultController() async {
    final String? raw = await _settings.getString(
      ShellKeys.updateLastCheckedAt,
    );
    return UpdateController.create(
      initialLastCheckedAt: raw == null ? null : DateTime.tryParse(raw),
      onLastCheckedAt: (DateTime t) => _settings.setString(
        ShellKeys.updateLastCheckedAt,
        t.toUtc().toIso8601String(),
      ),
      wifiOnly: () => _wifiOnlyNow,
    );
  }

  bool _wifiOnlyNow = false;

  Future<void> _dailyUpdateCheck() async {
    final UpdateController? c = _controller;
    if (c == null) return;
    _wifiOnlyNow = await _settings.getBool(SettingKeys.updateWifiOnly);
    final bool auto = await _settings.getBool(
      SettingKeys.updateAutoCheck,
      fallback: true,
    );
    if (!auto || !c.checkDue(ctx.now())) return;
    await c.checkForUpdates();
  }

  Future<bool> _calendarConnected() async {
    final String? raw = await _settings.getString(ShellKeys.calendarConnected);
    return (raw ?? '').trim().isNotEmpty;
  }

  /// Runs [body]; a failure is reported and swallowed.
  Future<void> _guard(String where, Future<void> Function() body) async {
    try {
      await body();
    } catch (error) {
      onError?.call(where, error);
    }
  }

  static Future<String?> _platformZone() async {
    final TimezoneInfo info = await FlutterTimezone.getLocalTimezone();
    return info.identifier;
  }
}
