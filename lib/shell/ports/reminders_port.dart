/// The Reminders pane's port: notification and exact-alarm permissions from
/// the reminders package, and the "Test it" notification.
library;

import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// [RemindersPort] over the reminders package.
final class AuroraRemindersPort implements RemindersPort {
  AuroraRemindersPort({
    this.permissions = const ReminderPermissions(),
    this.gateway,
  });

  final ReminderPermissions permissions;

  /// Shows the test notification. Null means the real notification plugin.
  final AlarmGateway? gateway;

  @override
  Future<NotificationAccess> notificationAccess() =>
      permissions.notificationAccess();

  @override
  Future<NotificationAccess> requestNotifications() =>
      permissions.requestNotifications();

  @override
  Future<bool?> exactAlarmsAllowed() => permissions.exactAlarmsAllowed();

  @override
  Future<bool?> requestExactAlarms() => permissions.requestExactAlarms();

  @override
  Future<bool> testReminder() async {
    try {
      final AlarmGateway target =
          gateway ?? FlutterAlarmGateway(FlutterLocalNotificationsPlugin());
      await target.showNow(
        id: 0x7e57,
        title: 'Test reminder',
        body: 'This is how your reminders will look.',
        payload: '',
        snoozeLabel: 'Snooze',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openSettings() => permissions.openSettings();
}
