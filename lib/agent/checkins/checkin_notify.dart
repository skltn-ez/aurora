/// The check-in notification: one quiet message on its own channel, shown
/// from the background isolate.
///
/// It initialises its own plugin instance there, with no tap or action
/// callbacks, so reminders' handlers in the app isolate are never replaced.
/// It shows only when the user has already granted notifications, and never
/// asks. Any failure returns false; it never throws into the run.
library;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../platform/reminders/reminders.dart';

/// Fixed id, so a new check-in replaces the previous one instead of piling up.
const int kCheckInNotificationId = 9301;

/// The check-in channel: quiet, low importance, no sound.
const String kCheckInChannelId = 'aurora_suggestions';

/// Show [text] as the check-in notification. Returns whether it was shown.
Future<bool> showCheckInNotification(
  String text, {
  FlutterLocalNotificationsPlugin? plugin,
}) async {
  try {
    final p = plugin ?? FlutterLocalNotificationsPlugin();
    await p.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(kAndroidNotificationIcon),
      ),
    );
    final android = p
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    if (await android.areNotificationsEnabled() != true) return false;
    await p.show(
      id: kCheckInNotificationId,
      title: 'Aurora',
      body: text,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          kCheckInChannelId,
          'Suggestions',
          color: kNotificationColor,
          channelDescription: 'Quiet check-ins from Aurora',
          importance: Importance.low,
          priority: Priority.low,
          playSound: false,
          enableVibration: false,
          visibility: NotificationVisibility.private,
          autoCancel: true,
        ),
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}
