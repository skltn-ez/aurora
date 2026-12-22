/// Runs check-ins in the background every 6 hours with WorkManager.
///
/// The callback runs in its own isolate with no UI. It opens the database
/// itself, shares it with the app when both are running, and always closes
/// it. Notifications are passed out through [CheckInNotify], which the app
/// wires to its reminder channel.
library;

import 'package:workmanager/workmanager.dart';

import '../../data/data.dart';
import '../../platform/reminders/reminders.dart';
import 'checkin_notify.dart';
import 'checkins.dart';

/// Shows one check-in notification text.
typedef CheckInNotify = Future<void> Function(String text);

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
/// notification text, if any. [db] and [ctx] are for tests; production leaves
/// them out, and the database is closed only when this call opened it.
Future<bool> runCheckInInBackground({
  AuroraDatabase? db,
  AppClock? ctx,
  CheckInNotify? notify,
}) async {
  final ownsDb = db == null;
  final database = db ?? AuroraDatabase.open();
  try {
    ensureTimeZonesInitialized();
    final clock = ctx ?? await deviceAppClock();
    final run = await CheckIns(db: database, ctx: clock).run(clock.now());
    final text = run.notification;
    if (text != null) {
      // A failed notification must not fail the run.
      try {
        await (notify ?? _showDefault)(text);
      } catch (_) {}
    }
    return true;
  } catch (_) {
    return false;
  } finally {
    if (ownsDb) await database.close();
  }
}
