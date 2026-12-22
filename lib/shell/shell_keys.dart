/// Setting keys the shell owns: first start, permission asks and the times
/// services last ran. They live in the settings table like every other
/// setting, so the change log and "Delete everything" cover them too.
library;

abstract final class ShellKeys {
  /// 'true' once the Welcome flow has finished. Never shown again after.
  static const welcomeDone = 'welcomeDone';

  /// 'true' once Aurora has asked for notification permission.
  static const notificationsAsked = 'notificationsAsked';

  /// Comma-separated ids of connected calendar providers ('phone').
  static const calendarConnected = 'calendarConnected';

  /// ISO time of the last calendar sync that finished.
  static const calendarLastSync = 'calendarLastSync';

  /// 'true' after a failed calendar sync, 'false' after a good one.
  static const calendarSyncFailed = 'calendarSyncFailed';

  /// ISO time of the last update check that finished.
  static const updateLastCheckedAt = 'updateLastCheckedAt';

  /// The time zone the reminders were last planned for.
  static const reminderZone = 'reminderZone';
}
