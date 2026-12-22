/// Permission state and request functions for notifications and exact
/// alarms, for the settings UI to call.
///
/// Nothing here runs at startup: the app only calls these when the user opens
/// the reminders settings or taps a reminder-related button.
library;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

/// Coarse notification-permission state for the UI.
enum NotificationAccess {
  /// The OS has not been asked yet, or the state is otherwise unknown.
  unknown,

  /// Notifications may be posted.
  granted,

  /// Notifications are off and can still be requested.
  denied,

  /// Notifications are off and the user must change it in system settings.
  permanentlyDenied,
}

/// Permissions reminders need, read and requested on demand.
class ReminderPermissions {
  const ReminderPermissions();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  /// Current notification permission.
  Future<NotificationAccess> notificationAccess() async {
    final status = await Permission.notification.status;
    return switch (status) {
      PermissionStatus.granted => NotificationAccess.granted,
      PermissionStatus.denied => NotificationAccess.denied,
      PermissionStatus.permanentlyDenied =>
        NotificationAccess.permanentlyDenied,
      _ => NotificationAccess.unknown,
    };
  }

  /// Ask for notification permission. Shows the system prompt on Android 13+;
  /// a no-op on older versions. Returns the resulting access state.
  Future<NotificationAccess> requestNotifications() async {
    await Permission.notification.request();
    return notificationAccess();
  }

  /// Whether exact alarms are currently allowed. With `USE_EXACT_ALARM` in
  /// the manifest this is true unless the user revoked it in system settings.
  /// Null when the platform cannot answer (non-Android).
  Future<bool?> exactAlarmsAllowed() async =>
      await _android?.canScheduleExactNotifications();

  /// Ask for exact alarms where the OS supports asking (the
  /// `SCHEDULE_EXACT_ALARM` route). With `USE_EXACT_ALARM` this normally
  /// reports already-granted. Null off Android.
  Future<bool?> requestExactAlarms() async =>
      await _android?.requestExactAlarmsPermission();

  /// Open the system notification settings for this app.
  Future<bool> openSettings() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final opened = await plugin.openAppNotificationSettings();
    return opened ?? await openAppSettings();
  }
}
