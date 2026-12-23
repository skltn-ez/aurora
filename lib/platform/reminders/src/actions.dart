/// Done / Snooze handling for reminder notifications.
///
/// Action taps run in a background isolate spawned by
/// flutter_local_notifications (a full Flutter engine, so plugins and the
/// bundled tz database work there). The handler opens the database itself and
/// writes through the repositories, so every change gets its change-log row
/// and Undo keeps working even though the app UI never ran.
library;

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../data/data.dart';
import 'alarms.dart';
import 'local_notifications.dart';
import 'payload.dart';
import 'planner.dart';
import 'time_zones.dart';

/// Entry point for notification actions that do not open the UI. Must be
/// top-level and annotated so the Dart compiler keeps it.
@pragma('vm:entry-point')
void reminderBackgroundHandler(NotificationResponse response) {
  unawaited(handleReminderAction(response));
}

/// Handle one action response. Safe to call directly in tests with a fake
/// [NotificationResponse]; production callers go through
/// [reminderBackgroundHandler].
Future<void> handleReminderAction(
  NotificationResponse response, {
  AuroraDatabase? db,
  AppClock? ctx,
  FlutterLocalNotificationsPlugin? plugin,
  AlarmGateway? gateway,
}) async {
  final payload = decodeReminderPayload(response.payload);
  if (payload == null) return;

  final ownsDb = db == null;
  final database = db ?? AuroraDatabase.open();
  try {
    ensureTimeZonesInitialized();
    final clock = ctx ?? await deviceAppClock();
    final alarms =
        gateway ??
        FlutterAlarmGateway(plugin ?? FlutterLocalNotificationsPlugin());

    // Deleted while its notification was still on screen: nothing to mark and
    // nothing to ring again.
    if (await _isGone(database, payload)) return;

    if (response.actionId == ReminderActions.done) {
      await _markDone(database, clock, payload);
    } else if (response.actionId == ReminderActions.snooze) {
      await _snooze(database, clock, alarms, payload);
    }
  } finally {
    if (ownsDb) await database.close();
  }
}

/// True when the thing a payload points at no longer exists (deleted while its
/// notification was on screen).
Future<bool> _isGone(AuroraDatabase db, ReminderPayload payload) async {
  switch (payload.kind) {
    case ReminderKind.task:
      final row = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(payload.refId))).getSingleOrNull();
      return row == null;
    case ReminderKind.habit:
      final row = await (db.select(
        db.habits,
      )..where((h) => h.id.equals(payload.refId))).getSingleOrNull();
      return row == null;
    case ReminderKind.event:
      final row = await (db.select(
        db.calendarEvents,
      )..where((e) => e.id.equals(payload.refId))).getSingleOrNull();
      return row == null;
  }
}

/// Mark the reminded thing done through its repository, so the change is
/// logged and undoable. Events have no done state; Done just dismisses them.
Future<void> _markDone(
  AuroraDatabase db,
  AppClock ctx,
  ReminderPayload payload,
) async {
  switch (payload.kind) {
    case ReminderKind.task:
      // Done from a notification is the user's own action.
      await TaskRepository(
        db,
        ctx,
      ).setDone(payload.refId, payload.day, true, who: 'user');
    case ReminderKind.habit:
      await _markHabitDone(db, ctx, payload);
    case ReminderKind.event:
      break;
  }
}

Future<void> _markHabitDone(
  AuroraDatabase db,
  AppClock ctx,
  ReminderPayload payload,
) async {
  final habit = await (db.select(
    db.habits,
  )..where((h) => h.id.equals(payload.refId))).getSingleOrNull();
  if (habit == null) return;
  final repo = HabitRepository(db, ctx);
  switch (habit.kind) {
    case 'check':
      await repo.setEntry(
        habitId: habit.id,
        day: payload.day,
        value: 1,
        who: 'user',
      );
    case 'count':
      // A limit habit's Done logs one, never the whole goal: pressing the
      // action once must not take a limit habit over it by itself.
      if (habit.atMost) {
        await repo.adjustCount(habit.id, payload.day, 1, who: 'user');
        return;
      }
      final times = habitReminderTimes(
        habit.reminderMinutes,
        habit.reminderEveryMinutes,
        habit.reminderUntilMinutes,
      );
      final repeating =
          cleanHabitRepeat(
            habit.reminderMinutes,
            habit.reminderEveryMinutes,
            habit.reminderUntilMinutes,
          ) !=
          null;
      if (repeating) {
        final goal = habit.goal ?? 1;
        var share = (goal / times.length).ceil();
        if (share < 1) share = 1;
        // One Done press must never finish the whole goal at once.
        if (goal > 1 && share >= goal) share = goal - 1;
        await repo.adjustCount(habit.id, payload.day, share, who: 'user');
      } else {
        await repo.setEntry(
          habitId: habit.id,
          day: payload.day,
          value: habit.goal ?? 1,
          who: 'user',
        );
      }
    case 'steps':
      final steps = await (db.select(
        db.habitSteps,
      )..where((s) => s.habitId.equals(habit.id))).get();
      await repo.setEntry(
        habitId: habit.id,
        day: payload.day,
        doneSteps: {for (var i = 0; i < steps.length; i++) i},
        who: 'user',
      );
  }
}

/// Re-arm the same reminder [snoozeMinutes] from now. The re-ring is a
/// one-shot marked `snz`, so the next plan sync neither cancels nor adopts
/// it.
Future<void> _snooze(
  AuroraDatabase db,
  AppClock ctx,
  AlarmGateway alarms,
  ReminderPayload payload,
) async {
  final settings = SettingsRepository(db, ctx);
  final minutes = await settings.getInt(
    SettingKeys.snoozeMinutes,
    fallback: 10,
  );
  final fireAt = ctx.clock().toUtc().add(Duration(minutes: minutes));

  // The id is derived from the reminder key so the scheduler can find and
  // cancel the re-ring (pending or already shown) when the item is done or
  // deleted. Probing forward only happens on the rare id collision.
  //
  // A second Snooze tap (the action fired twice, or the user tapped again)
  // must move the one re-ring, not add a second one: when a pending alarm
  // already is this reminder's snooze, reuse its id so the OS replaces it.
  final pending = await alarms.pendingAlarms();
  final used = {for (final p in pending) p.id};
  var id = ReminderScheduler.stableId('${payload.key}:snz');
  var probed = false;
  for (final p in pending) {
    final existing = decodeReminderPayload(p.payload);
    if (existing == null) continue;
    if (existing.key == payload.key && existing.snoozed) {
      id = p.id;
      probed = true;
      break;
    }
  }
  while (!probed && used.contains(id)) {
    id = (id + 1) & 0x3fffffff;
    if (id == 0) id = 1;
  }

  // The zone name only has to be known to the plugin; an unknown one still
  // preserves the instant (see FlutterAlarmGateway.scheduleAlarm).
  await alarms.scheduleAlarm(
    AlarmRequest(
      id: id,
      title: payload.title,
      body: payload.body,
      ringAtUtc: fireAt,
      zone: ctx.zoneName,
      payload: snoozeReminderPayload(
        payload,
        ringAtMillis: fireAt.millisecondsSinceEpoch,
      ),
      exact: await alarms.canScheduleExact(),
      snoozeLabel: snoozeLabel(minutes),
    ),
  );
}
