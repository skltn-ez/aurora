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
import 'package:timezone/timezone.dart' as tz;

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
}) async {
  final payload = decodeReminderPayload(response.payload);
  if (payload == null) return;

  final ownsDb = db == null;
  final database = db ?? AuroraDatabase.open();
  try {
    ensureTimeZonesInitialized();
    final clock = ctx ?? await deviceAppClock();
    final notifications = plugin ?? FlutterLocalNotificationsPlugin();

    if (response.actionId == ReminderActions.done) {
      await _markDone(database, clock, payload);
    } else if (response.actionId == ReminderActions.snooze) {
      await _snooze(database, clock, notifications, payload);
    }
  } finally {
    if (ownsDb) await database.close();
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
  FlutterLocalNotificationsPlugin plugin,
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
  final pending = await plugin.pendingNotificationRequests();
  final used = {for (final p in pending) p.id};
  var id = ReminderScheduler.stableId('${payload.key}:snz');
  while (used.contains(id)) {
    id = (id + 1) & 0x3fffffff;
    if (id == 0) id = 1;
  }

  tz.Location location;
  try {
    location = tz.getLocation(ctx.zoneName);
  } on tz.LocationNotFoundException {
    location = tz.UTC;
  }
  final exact =
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.canScheduleExactNotifications() ??
      true;

  await plugin.zonedSchedule(
    id: id,
    title: payload.title,
    body: payload.body,
    scheduledDate: tz.TZDateTime.from(fireAt, location),
    notificationDetails: reminderNotificationDetails(snoozeLabel(minutes)),
    payload: snoozeReminderPayload(
      payload,
      ringAtMillis: fireAt.millisecondsSinceEpoch,
    ),
    androidScheduleMode: exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
  );
}
