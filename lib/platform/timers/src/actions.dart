/// Pause / Resume / +1 min / Cancel / Stop handling for timer
/// notifications.
///
/// Entered through the one reminder background handler in
/// `lib/platform/reminders/src/actions.dart`, which hands timer payloads
/// here. The handler opens the database itself, changes the timer through
/// [TimerRepository] and syncs the phone right away.
library;

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../data/data.dart';
import '../../reminders/src/alarms.dart' show ReminderScheduler;
import '../../reminders/src/time_zones.dart'
    show deviceAppClock, ensureTimeZonesInitialized;
import 'gateway.dart';
import 'local_notifications.dart';
import 'payload.dart';
import 'sync.dart';

/// Handle one timer notification action. Safe to call directly in tests with
/// a scripted [NotificationResponse]; production goes through
/// `reminderBackgroundHandler`.
Future<void> handleTimerAction(
  NotificationResponse response, {
  AuroraDatabase? db,
  AppClock? ctx,
  TimerGateway? gateway,
  FlutterLocalNotificationsPlugin? plugin,
  TimerSync? sync,
}) async {
  final TimerPayload? payload = decodeTimerPayload(response.payload);
  if (payload == null) return;

  final bool ownsDb = db == null;
  AuroraDatabase? database = db;
  AppClock? clock = ctx;
  final TimerGateway alarms =
      gateway ??
      FlutterTimerGateway(plugin ?? FlutterLocalNotificationsPlugin());
  try {
    database ??= AuroraDatabase.open();
    ensureTimeZonesInitialized();
    clock ??= await deviceAppClock();
    final AppClock nowClock = clock;
    final AuroraDatabase openDb = database;
    final TimerRepository repo = TimerRepository(openDb, nowClock);
    final CountdownTimer? timer = await repo.byId(payload.timerId);
    if (timer == null) {
      // Gone: only remove the notification.
      await _removeFor(alarms, payload.timerId, response.id);
      return;
    }
    final String? action = response.actionId;
    if (action == null) return;
    switch (action) {
      case TimerActions.pause:
        await repo.pause(timer.id, who: 'user');
      case TimerActions.resume:
        await repo.resume(timer.id, who: 'user');
      case TimerActions.addMinute:
        await repo.addTime(timer.id, const Duration(minutes: 1), who: 'user');
      case TimerActions.cancel:
        await repo.cancel(timer.id, who: 'user');
      case TimerActions.stop:
        if (timer.isActiveAt(nowClock.now())) {
          await repo.cancel(timer.id, who: 'user');
        } else {
          await _removeFor(alarms, timer.id, response.id);
        }
      default:
        return;
    }
    final TimerSync syncer =
        sync ?? TimerSync(db: openDb, ctx: nowClock, gateway: alarms);
    final TimerSyncReport report;
    try {
      report = await syncer.sync();
    } finally {
      if (sync == null) await syncer.dispose();
    }
    if (report.failed > 0) {
      await _warnFailed(alarms, payload, response);
    }
  } catch (_) {
    await _warnFailed(alarms, payload, response);
  } finally {
    if (ownsDb) await database?.close();
  }
}

/// Cancel every notification that belongs to [timerId], plus the pressed
/// one when it is known.
Future<void> _removeFor(
  TimerGateway alarms,
  String timerId,
  int? responseId,
) async {
  final ids = <int>{?responseId};
  try {
    for (final n in await alarms.pendingNotifications()) {
      final p = decodeTimerPayload(n.payload);
      if (p != null && p.timerId == timerId) ids.add(n.id);
    }
  } catch (_) {
    // The pressed notification is still cancelled below.
  }
  try {
    for (final n in await alarms.activeNotifications()) {
      final p = decodeTimerPayload(n.payload);
      if (p != null && p.timerId == timerId) ids.add(n.id);
    }
  } catch (_) {
    // The pressed notification is still cancelled below.
  }
  for (final id in ids) {
    try {
      await alarms.cancelNotification(id);
    } catch (_) {
      // Nothing more can be done for this one.
    }
  }
}

Future<void> _warnFailed(
  TimerGateway alarms,
  TimerPayload payload,
  NotificationResponse response,
) async {
  try {
    await alarms.showFailure(
      id: ReminderScheduler.stableId('timer:${payload.timerId}:error'),
      title: "Couldn't change this timer",
      body: payload.name,
      payload: response.payload ?? '',
    );
  } catch (_) {
    // Nothing more can be done.
  }
}
