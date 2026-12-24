import 'dart:async';

import 'package:aurora/platform/timers/timers.dart';

/// In-memory timer gateway that records what was asked for.
class FakeTimerGateway implements TimerGateway {
  final List<PhoneNotification> pending = <PhoneNotification>[];
  final List<PhoneNotification> active = <PhoneNotification>[];
  final List<TimerNotificationRequest> shown = <TimerNotificationRequest>[];
  final List<TimerAlarmRequest> scheduled = <TimerAlarmRequest>[];
  final List<int> cancelled = <int>[];
  final List<String> failures = <String>[];
  final Set<int> failIds = <int>{};
  bool exact = true;
  bool failActive = false;
  bool failPending = false;
  bool failFailure = false;
  Completer<void>? gate;
  final List<String> log = <String>[];

  @override
  Future<List<PhoneNotification>> pendingNotifications() async {
    log.add('pending');
    if (failPending) throw StateError('no pending list');
    if (gate != null) await gate!.future;
    return List.of(pending);
  }

  @override
  Future<List<PhoneNotification>> activeNotifications() async {
    log.add('active');
    if (failActive) throw StateError('no active list');
    if (gate != null) await gate!.future;
    return List.of(active);
  }

  @override
  Future<void> showNotification(TimerNotificationRequest request) async {
    log.add('show:${request.id}');
    if (failIds.contains(request.id)) throw StateError('refused');
    shown.add(request);
    active.removeWhere((n) => n.id == request.id);
    active.add(
      PhoneNotification(
        id: request.id,
        title: request.title,
        body: request.body,
        payload: request.payload,
      ),
    );
  }

  @override
  Future<void> scheduleAlarm(TimerAlarmRequest request) async {
    log.add('schedule:${request.id}');
    if (failIds.contains(request.id)) throw StateError('refused');
    scheduled.add(request);
    pending.removeWhere((n) => n.id == request.id);
    pending.add(
      PhoneNotification(
        id: request.id,
        title: request.title,
        body: request.body,
        payload: request.payload,
      ),
    );
  }

  @override
  Future<void> cancelNotification(int id) async {
    log.add('cancel:$id');
    cancelled.add(id);
    pending.removeWhere((n) => n.id == id);
    active.removeWhere((n) => n.id == id);
  }

  bool notify = true;

  @override
  Future<bool> canNotify() async => notify;

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<void> showFailure({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    log.add('failure:$id');
    if (failFailure) throw StateError('refused');
    failures.add(title);
  }
}
