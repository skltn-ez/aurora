/// The phone-notification boundary for timers, behind an interface so tests
/// can use a fake.
library;

/// A notification the plugin knows about, pending or currently shown.
class PhoneNotification {
  const PhoneNotification({
    required this.id,
    this.title,
    this.body,
    this.payload,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
}

/// A countdown or paused notification to post right now.
class TimerNotificationRequest {
  const TimerNotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
    required this.paused,
    required this.whenMillis,
    required this.leftMillis,
  });

  final int id;
  final String title;
  final String body;
  final String payload;

  /// True for a paused timer: no chronometer and no timeout.
  final bool paused;

  /// The end time for the chronometer, or now when paused.
  final int whenMillis;

  /// What is left, at least 1 ms. Used for the running notification's
  /// timeout.
  final int leftMillis;
}

enum TimerAlarmKind { ring, late }

/// A ring or follow-up to schedule at [fireAtUtc].
class TimerAlarmRequest {
  const TimerAlarmRequest({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.payload,
    required this.fireAtUtc,
    required this.zone,
    required this.exact,
  });

  final int id;
  final TimerAlarmKind kind;
  final String title;
  final String body;
  final String payload;
  final DateTime fireAtUtc;
  final String zone;

  /// True when exact alarms are allowed; the OS uses alarmClock. False
  /// falls back to inexactAllowWhileIdle.
  final bool exact;
}

/// Platform notifications: show, schedule, cancel, list and check exact-alarm
/// permission.
abstract class TimerGateway {
  /// Scheduled notifications that have not fired yet.
  Future<List<PhoneNotification>> pendingNotifications();

  /// Notifications currently showing (Android's getActiveNotifications).
  Future<List<PhoneNotification>> activeNotifications();

  /// Show a countdown or paused notification now.
  Future<void> showNotification(TimerNotificationRequest request);

  /// Schedule the ring or the quiet follow-up.
  Future<void> scheduleAlarm(TimerAlarmRequest request);

  /// Cancel the pending or shown notification [id].
  Future<void> cancelNotification(int id);

  /// Whether Android lets Aurora show notifications at all.
  Future<bool> canNotify();

  /// Whether exact alarms are allowed on this phone.
  Future<bool> canScheduleExact();

  /// Show the one warning when an action could not change its timer.
  Future<void> showFailure({
    required int id,
    required String title,
    required String body,
    required String payload,
  });
}
