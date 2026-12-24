import 'package:aurora/agent/checkins/checkin_notify.dart';
import 'package:aurora/agent/checkins/checkin_scheduler.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmanager/workmanager.dart';

import 'support.dart';

const SyncReport _okReport = SyncReport(
  kept: 0,
  scheduled: 0,
  rescheduled: 0,
  cancelled: 0,
  dropped: 0,
  exactAllowed: true,
);

const SyncReport _failedReport = SyncReport(
  kept: 0,
  scheduled: 0,
  rescheduled: 0,
  cancelled: 0,
  dropped: 0,
  failed: 1,
  exactAllowed: true,
);

/// Records what the scheduler asks WorkManager to do.
class FakeHost implements CheckInJobHost {
  Function? initialized;
  String? uniqueName;
  String? taskName;
  Duration? frequency;
  ExistingPeriodicWorkPolicy? policy;
  Constraints? constraints;

  @override
  Future<void> initialize(Function callbackDispatcher) async {
    initialized = callbackDispatcher;
  }

  @override
  Future<void> registerPeriodic({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
    required Constraints constraints,
  }) async {
    this.uniqueName = uniqueName;
    this.taskName = taskName;
    this.frequency = frequency;
    policy = existingWorkPolicy;
    this.constraints = constraints;
  }
}

void main() {
  test('registers one 6-hourly job that keeps an existing schedule', () async {
    final host = FakeHost();
    final scheduler = CheckInScheduler(host: host);
    await scheduler.register();

    expect(host.uniqueName, 'aurora.checkins');
    expect(host.taskName, 'aurora.checkins.run');
    expect(host.frequency, const Duration(hours: 6));
    expect(host.policy, ExistingPeriodicWorkPolicy.keep);
    expect(host.constraints?.networkType, NetworkType.notRequired);
  });

  test('initialize hands WorkManager the top-level callback', () async {
    final host = FakeHost();
    await CheckInScheduler(host: host).initialize();
    expect(host.initialized, same(checkInCallbackDispatcher));
  });

  test('a background pass stores suggestions and hands the text out', () async {
    final env = envAt();
    addTearDown(env.close);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    final texts = <String>[];
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => texts.add(text),
      syncReminders: (db, ctx) async => _okReport,
    );

    expect(ok, isTrue);
    expect(texts, ['A bill is due soon.']);
    // The database was passed in, so the pass must not have closed it.
    expect(await env.suggestions.watchOpen().first, hasLength(1));
  });

  test('a background pass with nothing to say returns true quietly', () async {
    final env = envAt();
    addTearDown(env.close);
    final texts = <String>[];
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => texts.add(text),
      syncReminders: (db, ctx) async => _okReport,
    );
    expect(ok, isTrue);
    expect(texts, isEmpty);
  });

  test('a failing notification does not fail the run', () async {
    final env = envAt();
    addTearDown(env.close);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => throw StateError('boom'),
    );
    expect(ok, isTrue);
  });

  test('a background pass sets the reminders again', () async {
    final env = envAt();
    addTearDown(env.close);
    var synced = 0;
    Future<bool> run({bool fails = false}) => runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async {},
      syncReminders: (db, ctx) async {
        synced++;
        expect(db, same(env.db));
        if (fails) throw StateError('no plugin');
        return _okReport;
      },
    );
    expect(await run(), isTrue);
    expect(synced, 1);
    // A failed sync never costs the check-in.
    expect(await run(fails: true), isTrue);
    expect(synced, 2);
  });

  test(
    'a background pass sets the timers again beside the reminders',
    () async {
      final env = envAt();
      addTearDown(env.close);
      var timersSynced = 0;
      final ok = await runCheckInInBackground(
        db: env.db,
        ctx: env.clock.ctx,
        notify: (text) async {},
        syncReminders: (db, ctx) async => _okReport,
        syncTimers: (db, ctx) async {
          timersSynced++;
          expect(db, same(env.db));
          return TimerSyncReport.empty;
        },
      );
      expect(ok, isTrue);
      expect(timersSynced, 1);
    },
  );

  test('a timer sync failure never costs the check-in', () async {
    final env = envAt();
    addTearDown(env.close);
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async {},
      syncReminders: (db, ctx) async => _okReport,
      syncTimers: (db, ctx) async => throw StateError('no plugin'),
    );
    expect(ok, isTrue);
  });

  test('a failed reminder sync warns once a day', () async {
    final env = envAt();
    addTearDown(env.close);
    final texts = <String>[];
    Future<bool> run() => runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => texts.add(text),
      syncReminders: (db, ctx) async => throw StateError('no plugin'),
    );

    expect(await run(), isTrue);
    expect(texts, contains(kRemindersWarning));
    expect(await env.settings.getString(kRemindersWarnedDayKey), '2025-12-22');
    // A note the app keeps for itself, never a line in History.
    final rows = await env.db.select(env.db.changeLogs).get();
    expect(
      rows.where((r) => r.visible && r.summary.contains('remindersWarned')),
      isEmpty,
    );

    texts.clear();
    expect(await run(), isTrue);
    expect(texts, isEmpty);

    env.clock.now = env.clock.now.add(const Duration(days: 1));
    expect(await run(), isTrue);
    expect(texts, [kRemindersWarning]);
  });

  test('a sync report with failed alarms also warns', () async {
    final env = envAt();
    addTearDown(env.close);
    final texts = <String>[];
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => texts.add(text),
      syncReminders: (db, ctx) async => _failedReport,
    );
    expect(ok, isTrue);
    expect(texts, [kRemindersWarning]);
  });

  test('the warning stays quiet during quiet hours', () async {
    final env = envAt(atDay('2025-12-22', 23, 30));
    addTearDown(env.close);
    final texts = <String>[];
    Future<bool> run() => runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => texts.add(text),
      syncReminders: (db, ctx) async => throw StateError('no plugin'),
    );

    expect(await run(), isTrue);
    expect(texts, isEmpty);

    await env.settings.setBool('quietHours', false);
    expect(await run(), isTrue);
    expect(texts, [kRemindersWarning]);
  });

  test('a failing warning does not fail the run', () async {
    final env = envAt();
    addTearDown(env.close);
    final ok = await runCheckInInBackground(
      db: env.db,
      ctx: env.clock.ctx,
      notify: (text) async => throw StateError('no notification'),
      syncReminders: (db, ctx) async => throw StateError('no plugin'),
    );
    expect(ok, isTrue);
  });

  test('the default notifier never throws in a test isolate', () async {
    final env = envAt();
    addTearDown(env.close);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    expect(
      await runCheckInInBackground(db: env.db, ctx: env.clock.ctx),
      isTrue,
    );
    expect(await showCheckInNotification('Hi'), isFalse);
  });
}
