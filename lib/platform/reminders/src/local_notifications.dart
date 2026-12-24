/// [AlarmGateway] on top of flutter_local_notifications, plus plugin
/// initialisation and the notification layout (Done / Snooze actions, private
/// lock-screen visibility).
library;

import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'alarms.dart';
import 'payload.dart';
import 'time_zones.dart';

/// The Android drawable used as the status-bar icon: Aurora's white
/// face on transparent (`res/drawable/ic_notification.xml`, kept alive for the
/// resource shrinker by `res/raw/keep.xml`).
const String kAndroidNotificationIcon = 'ic_notification';

/// The blue Android tints that icon with.
const Color kNotificationColor = Color(0xFF1F6BFF);

/// The reminders notification channel.
const String kReminderChannelId = 'aurora_reminders';

/// Build the [NotificationDetails] every Aurora reminder uses.
NotificationDetails reminderNotificationDetails(String snoozeLabel) {
  return NotificationDetails(
    android: AndroidNotificationDetails(
      kReminderChannelId,
      'Reminders',
      color: kNotificationColor,
      channelDescription: 'Reminders for tasks, events and habits',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      // Private: on a secure lock screen Android hides the title and body
      // when the user has chosen to hide sensitive content.
      visibility: NotificationVisibility.private,
      playSound: true,
      enableVibration: true,
      autoCancel: true,
      actions: [
        AndroidNotificationAction(
          ReminderActions.done,
          'Done',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          ReminderActions.snooze,
          snoozeLabel,
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    ),
  );
}

/// AlarmGateway over [FlutterLocalNotificationsPlugin].
class FlutterAlarmGateway implements AlarmGateway {
  FlutterAlarmGateway(this.plugin);

  final FlutterLocalNotificationsPlugin plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<List<PendingAlarm>> pendingAlarms() async {
    final requests = await plugin.pendingNotificationRequests();
    return [
      for (final r in requests)
        PendingAlarm(id: r.id, title: r.title, payload: r.payload),
    ];
  }

  @override
  Future<void> scheduleAlarm(AlarmRequest request) {
    ensureTimeZonesInitialized();
    // The instant is already resolved, so an unknown zone name must not
    // throw: fall back to UTC, which preserves the instant exactly.
    tz.Location location;
    try {
      location = tz.getLocation(request.zone);
    } on tz.LocationNotFoundException {
      location = tz.UTC;
    }
    return plugin.zonedSchedule(
      id: request.id,
      title: request.title,
      body: request.body,
      scheduledDate: tz.TZDateTime.from(request.ringAtUtc.toUtc(), location),
      notificationDetails: reminderNotificationDetails(request.snoozeLabel),
      payload: request.payload,
      androidScheduleMode: request.exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancelAlarm(int id) => plugin.cancel(id: id);

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) {
    return plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: reminderNotificationDetails(snoozeLabel),
      payload: payload,
    );
  }
}

/// Initialise the plugin for reminders. Called once by [ReminderSync]; safe
/// to call again (the plugin ignores repeat initialises).
///
/// [onResponse] fires for taps on the notification body (actions go to the
/// background isolate instead). Never requests permissions here — the UI asks
/// for them when the user opts in.
/// True once [initializeReminderPlugin] has installed the plugin's single
/// response callback in this process. Timers share that callback.
bool reminderPluginInitialized = false;

Future<bool?> initializeReminderPlugin({
  required FlutterLocalNotificationsPlugin plugin,
  required void Function(NotificationResponse response) onResponse,
  required DidReceiveBackgroundNotificationResponseCallback
  onBackgroundResponse,
}) {
  reminderPluginInitialized = true;
  return plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings(kAndroidNotificationIcon),
    ),
    onDidReceiveNotificationResponse: onResponse,
    onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
  );
}
