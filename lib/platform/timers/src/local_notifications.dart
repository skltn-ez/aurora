/// [TimerGateway] on top of flutter_local_notifications, plus the timer
/// notification layouts and their two channels.
library;

import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../reminders/src/local_notifications.dart'
    show initializeReminderPlugin, kNotificationColor;
import '../../reminders/src/actions.dart' show reminderBackgroundHandler;
import 'gateway.dart';
import 'payload.dart';
import '../../reminders/src/time_zones.dart' show ensureTimeZonesInitialized;

/// The silent countdown channel and the quiet late follow-up.
const String kTimerRunningChannelId = 'aurora_timer_running';

/// The insistence ring.
const String kTimerDoneChannelId = 'aurora_timer_done';

/// Notification.FLAG_INSISTENT: keep sounding until the ring is answered.
const int kFlagInsistent = 0x00000004;

/// Two minutes: how long the ring and the late follow-up wait.
const Duration kTimerRingTimeout = Duration(minutes: 2);

List<AndroidNotificationAction> _runningActions(bool paused) => [
  if (paused)
    const AndroidNotificationAction(
      TimerActions.resume,
      'Resume',
      showsUserInterface: false,
      cancelNotification: true,
    )
  else
    const AndroidNotificationAction(
      TimerActions.pause,
      'Pause',
      showsUserInterface: false,
      cancelNotification: true,
    ),
  const AndroidNotificationAction(
    TimerActions.addMinute,
    '+1 min',
    showsUserInterface: false,
    cancelNotification: true,
  ),
  const AndroidNotificationAction(
    TimerActions.cancel,
    'Cancel',
    showsUserInterface: false,
    cancelNotification: true,
  ),
];

List<AndroidNotificationAction> _ringActions() => const [
  AndroidNotificationAction(
    TimerActions.stop,
    'Stop',
    showsUserInterface: false,
    cancelNotification: true,
  ),
  AndroidNotificationAction(
    TimerActions.addMinute,
    '+1 min',
    showsUserInterface: false,
    cancelNotification: true,
  ),
];

AndroidNotificationDetails runningDetails(TimerNotificationRequest r) {
  if (r.paused) {
    return AndroidNotificationDetails(
      kTimerRunningChannelId,
      'Timers',
      color: kNotificationColor,
      channelDescription: 'Countdown timers that are running',
      importance: Importance.low,
      priority: Priority.low,
      playSound: false,
      enableVibration: false,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      category: AndroidNotificationCategory.progress,
      actions: _runningActions(true),
    );
  }
  return AndroidNotificationDetails(
    kTimerRunningChannelId,
    'Timers',
    color: kNotificationColor,
    channelDescription: 'Countdown timers that are running',
    importance: Importance.low,
    priority: Priority.low,
    playSound: false,
    enableVibration: false,
    ongoing: true,
    autoCancel: false,
    onlyAlertOnce: true,
    showWhen: true,
    when: r.whenMillis,
    usesChronometer: true,
    chronometerCountDown: true,
    timeoutAfter: r.leftMillis,
    requestPromotedOngoing: true,
    category: AndroidNotificationCategory.stopwatch,
    actions: _runningActions(false),
  );
}

AndroidNotificationDetails ringDetails() => AndroidNotificationDetails(
  kTimerDoneChannelId,
  'Timer finished',
  color: kNotificationColor,
  channelDescription: 'Timers that reached zero',
  importance: Importance.max,
  priority: Priority.max,
  playSound: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
  enableVibration: true,
  category: AndroidNotificationCategory.alarm,
  visibility: NotificationVisibility.private,
  timeoutAfter: kTimerRingTimeout.inMilliseconds,
  additionalFlags: Int32List.fromList(<int>[kFlagInsistent]),
  actions: _ringActions(),
);

AndroidNotificationDetails lateDetails() => AndroidNotificationDetails(
  kTimerRunningChannelId,
  'Timers',
  color: kNotificationColor,
  channelDescription: 'Countdown timers that are running',
  importance: Importance.low,
  priority: Priority.low,
  playSound: false,
  enableVibration: false,
  category: AndroidNotificationCategory.reminder,
  actions: _ringActions(),
);

AndroidNotificationDetails failureDetails() => const AndroidNotificationDetails(
  kTimerRunningChannelId,
  'Timers',
  color: kNotificationColor,
  channelDescription: 'Countdown timers that are running',
  importance: Importance.low,
  priority: Priority.low,
  playSound: false,
  enableVibration: false,
  autoCancel: true,
);

/// [TimerGateway] over [FlutterLocalNotificationsPlugin].
class FlutterTimerGateway implements TimerGateway {
  FlutterTimerGateway(this.plugin);

  final FlutterLocalNotificationsPlugin plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<List<PhoneNotification>> pendingNotifications() async {
    final requests = await plugin.pendingNotificationRequests();
    return [
      for (final r in requests)
        PhoneNotification(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.payload,
        ),
    ];
  }

  @override
  Future<List<PhoneNotification>> activeNotifications() async {
    final active = await plugin.getActiveNotifications();
    return [
      for (final a in active)
        if (a.id != null)
          PhoneNotification(
            id: a.id!,
            title: a.title,
            body: a.body,
            payload: a.payload,
          ),
    ];
  }

  @override
  Future<void> showNotification(TimerNotificationRequest request) {
    return plugin.show(
      id: request.id,
      title: request.title,
      body: request.body,
      notificationDetails: NotificationDetails(
        android: runningDetails(request),
      ),
      payload: request.payload,
    );
  }

  @override
  Future<void> scheduleAlarm(TimerAlarmRequest request) {
    ensureTimeZonesInitialized();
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
      scheduledDate: tz.TZDateTime.from(request.fireAtUtc.toUtc(), location),
      notificationDetails: NotificationDetails(
        android: request.kind == TimerAlarmKind.ring
            ? ringDetails()
            : lateDetails(),
      ),
      payload: request.payload,
      androidScheduleMode: request.exact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancelNotification(int id) => plugin.cancel(id: id);

  @override
  Future<bool> canNotify() async =>
      await _android?.areNotificationsEnabled() ?? true;

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<void> showFailure({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) {
    return plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(android: failureDetails()),
      payload: payload,
    );
  }
}

/// Initialise the one notification plugin for timers when reminders have not
/// done so already. Safe to call again: the plugin ignores repeat inits.
Future<void> initializeTimerPlugin({
  required FlutterLocalNotificationsPlugin plugin,
  required void Function(NotificationResponse response) onResponse,
}) async {
  await initializeReminderPlugin(
    plugin: plugin,
    onResponse: onResponse,
    onBackgroundResponse: reminderBackgroundHandler,
  );
}
