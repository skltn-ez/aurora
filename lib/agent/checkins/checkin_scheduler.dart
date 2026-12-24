/// Runs check-ins in the background every 6 hours with WorkManager.
///
/// The callback runs in its own isolate with no UI. It opens the database
/// itself, shares it with the app when both are running, and always closes
/// it. Notifications are passed out through [CheckInNotify], which the app
/// wires to its reminder channel.
library;

import 'package:workmanager/workmanager.dart';

import '../../data/data.dart';
import '../../online/phone/online_background.dart';
import '../../platform/reminders/reminders.dart' hide inQuietHours;
import '../../platform/timers/timers.dart';
import 'checkin_notify.dart';
import 'checkins.dart';

/// Shows one notification text, for a check-in or a reminders warning.
typedef CheckInNotify = Future<void> Function(String text);

/// Runs the reminder sync again and returns what it did.
typedef CheckInSyncReminders = Future<SyncReport> Function(
  AuroraDatabase db,
  AppClock ctx,
);

/// Runs the timer sync again and returns what it did.
typedef CheckInSyncTimers = Future<TimerSyncReport> Function(
  AuroraDatabase db,
  AppClock ctx,
);

/// Runs one short Aurora online sync, at most a minute.
typedef CheckInSyncOnline = Future<void> Function(
  AuroraDatabase db,
  AppClock ctx,
);

/// The settings key remembering the last day a reminder-sync warning was
/// shown, so the background run does not warn twice in one day.
const String kRemindersWarnedDayKey = 'remindersWarnedDay';

/// The warning shown when the background run could not set reminders.
const String kRemindersWarning =
    "Aurora couldn't set your reminders. Open Aurora to set them again.";

/// The part of WorkManager the scheduler uses, so tests can fake it.
abstract class CheckInJobHost {
  Future<void> initialize(Function callbackDispatcher);

  Future<void> registerPeriodic({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
    required Constraints constraints,
  });
}

/// The real host: forwards to the WorkManager singleton.
class WorkmanagerJobHost implements CheckInJobHost {
  WorkmanagerJobHost([Workmanager? manager])
    : _manager = manager ?? Workmanager();

  final Workmanager _manager;

  @override
  Future<void> initialize(Function callbackDispatcher) =>
      _manager.initialize(callbackDispatcher);

  @override
  Future<void> registerPeriodic({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
    required Constraints constraints,
  }) => _manager.registerPeriodicTask(
    uniqueName,
    taskName,
    frequency: frequency,
    existingWorkPolicy: existingWorkPolicy,
    constraints: constraints,
  );
}

class CheckInScheduler {
  CheckInScheduler({CheckInJobHost? host})
    : _host = host ?? WorkmanagerJobHost();

  /// One schedule for the app; a second registration keeps the first.
  static const uniqueName = 'aurora.checkins';
  static const taskName = 'aurora.checkins.run';
  static const interval = Duration(hours: 6);

  final CheckInJobHost _host;

  /// Set up the WorkManager callback. Call once at startup.
  Future<void> initialize() => _host.initialize(checkInCallbackDispatcher);

  /// Schedule the 6-hourly run. Keeps an existing schedule with this name.
  Future<void> register() => _host.registerPeriodic(
    uniqueName: uniqueName,
    taskName: taskName,
    frequency: interval,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    constraints: Constraints(networkType: NetworkType.notRequired),
  );
}

Future<void> _showDefault(String text) async {
  await showCheckInNotification(text);
}

/// Sets the alarms again without the app being open, so reminders keep coming
/// when the app is not opened for weeks and move to the new local time after
/// the phone changes its time zone.
Future<SyncReport> _syncReminders(AuroraDatabase db, AppClock ctx) async {
  final reminders = ReminderSync(db: db, ctx: ctx);
  try {
    return await reminders.sync();
  } finally {
    await reminders.dispose();
  }
}

/// Re-set the timer notifications beside the reminders, so a phone that has
/// not opened Aurora for a while still has its rings and countdowns.
Future<TimerSyncReport> _syncTimers(AuroraDatabase db, AppClock ctx) async {
  final timers = TimerSync(db: db, ctx: ctx);
  try {
    return await timers.sync();
  } finally {
    await timers.dispose();
  }
}

/// One short Aurora online sync. It skips itself when the app's engine is
/// alive, and never uses more than a minute.
Future<void> _syncOnline(AuroraDatabase db, AppClock ctx) =>
    syncOnlineInBackground(db: db, clock: ctx);

/// Warn that reminders could not be set, at most once a day and never during
/// quiet hours. A failure here never fails the background run.
Future<void> _warnReminders(
  AuroraDatabase db,
  AppClock clock,
  CheckInNotify notify,
) async {
  try {
    final settings = SettingsRepository(db, clock);
    final String today = clock.today();
    if (await settings.getString(kRemindersWarnedDayKey) == today) return;
    if (await inQuietHours(settings, db, clock, clock.now())) return;
    await notify(kRemindersWarning);
    await settings.setString(kRemindersWarnedDayKey, today, who: 'aurora');
  } catch (_) {
    // A warning must never cost the check-in.
  }
}

/// WorkManager entry point. Must be top-level and annotated.
@pragma('vm:entry-point')
void checkInCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    if (task != CheckInScheduler.taskName) return true;
    return runCheckInInBackground();
  });
}

/// One background pass: open the database, run, close it. Returns false when
/// the run failed, so WorkManager retries later. [notify] shows the one
/// notification text, if any. [db], [ctx] and [syncReminders]
/// are for tests; production leaves them out, and the database is closed only when this call opened it.
Future<bool> runCheckInInBackground({
  AuroraDatabase? db,
  AppClock? ctx,
  CheckInNotify? notify,
  CheckInSyncReminders? syncReminders,
  CheckInSyncTimers? syncTimers,
  CheckInSyncOnline? syncOnline,
}) async {
  final ownsDb = db == null;
  final database = db ?? AuroraDatabase.open();
  try {
    ensureTimeZonesInitialized();
    final clock = ctx ?? await deviceAppClock();
    final show = notify ?? _showDefault;
    // First a short online sync, at most a minute. A failed sync must never
    // cost a reminder or a check-in.
    try {
      await (syncOnline ?? _syncOnline)(database, clock);
    } catch (_) {}
    // First and on its own: a failed check-in must not cost a reminder, and a
    // failed sync must not cost the check-in.
    var remindersFailed = false;
    try {
      final report = await (syncReminders ?? _syncReminders)(database, clock);
      remindersFailed = report.failed > 0;
    } catch (_) {
      remindersFailed = true;
    }
    if (remindersFailed) {
      await _warnReminders(database, clock, show);
    }
    // Beside the reminders, so timers stay on the phone too. A timer
    // failure never costs the check-in.
    try {
      await (syncTimers ?? _syncTimers)(database, clock);
    } catch (_) {
      // Today warns about it the next time the app opens.
    }
    final run = await CheckIns(db: database, ctx: clock).run(clock.now());
    final text = run.notification;
    if (text != null) {
      // A failed notification must not fail the run.
      try {
        await show(text);
      } catch (_) {}
    }
    return true;
  } catch (_) {
    return false;
  } finally {
    if (ownsDb) await database.close();
  }
}
