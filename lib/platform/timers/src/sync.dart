/// Wires the stored timers to the phone's notifications.
///
/// [TimerSync] is the app's handle on countdown timers: call [initialize]
/// once at startup, [sync] whenever the timers change, and listen to [taps]
/// for a tap on the notification body. It never prompts for permission.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../data/data.dart';
import '../../reminders/src/alarms.dart' show ReminderScheduler;
import '../../reminders/src/local_notifications.dart'
    show reminderPluginInitialized;
import 'gateway.dart';
import 'local_notifications.dart';
import 'payload.dart';

/// True while Aurora could not set its timers on this phone. Today warns
/// about it, separately from reminders so a good reminder sync cannot hide a
/// timer failure.
final ValueNotifier<bool> timersFailed = ValueNotifier<bool>(false);

/// Phone-only hidden setting: timer id to what its countdown notification
/// last showed, so a swiped notification does not come back on its own.
const String timerLastShownKey = 'timerLastShown';

/// A quiet follow-up is scheduled this long after the timer ends.
const Duration timerLateDelay = Duration(minutes: 2);

/// What one [TimerSync.sync] run did.
class TimerSyncReport {
  const TimerSyncReport({
    required this.kept,
    required this.shown,
    required this.scheduled,
    required this.cancelled,
    required this.failed,
    required this.exactAllowed,
  });

  /// Notifications and alarms that already matched the stored timers.
  final int kept;

  /// Countdown or paused notifications posted now.
  final int shown;

  /// Ring and late follow-up alarms set.
  final int scheduled;

  /// Notifications or alarms removed.
  final int cancelled;

  /// Calls the OS refused. One failure never stops the other timers.
  final int failed;

  /// Whether exact alarms were allowed for this run.
  final bool exactAllowed;

  /// Nothing belongs on the phone.
  static const empty = TimerSyncReport(
    kept: 0,
    shown: 0,
    scheduled: 0,
    cancelled: 0,
    failed: 0,
    exactAllowed: false,
  );
}

class _Seen {
  const _Seen(this.notification, this.payload);

  final PhoneNotification notification;
  final TimerPayload payload;

  int get id => notification.id;
}

class _TimerIds {
  const _TimerIds({required this.run, required this.done, required this.late});

  final int run;
  final int done;
  final int late;
}

class _Show {
  const _Show(this.timerId, this.signature, this.request);

  final String timerId;
  final String signature;
  final TimerNotificationRequest request;
}

class TimerSync {
  TimerSync({
    required this.db,
    required this.ctx,
    TimerGateway? gateway,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _gateway =
           gateway ??
           FlutterTimerGateway(plugin ?? FlutterLocalNotificationsPlugin()),
       _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final AuroraDatabase db;
  final AppClock ctx;
  final TimerGateway _gateway;
  final FlutterLocalNotificationsPlugin _plugin;

  Future<void> _tail = Future.value();

  /// The report from the most recent [sync].
  TimerSyncReport? lastReport;

  /// True once a sync in this process has checked what the phone shows. A
  /// missing notification before that is shown again (a restart or update
  /// cleared it); after that a missing, unchanged one was swiped by the user.
  bool _reconciled = false;

  /// What this process last posted or found showing for each timer.
  final Map<String, String> _posted = <String, String>{};

  final _taps = StreamController<TimerPayload>.broadcast();
  TimerPayload? _pendingTap;

  /// Payloads of timer notifications the user tapped (body tap). A tap that
  /// happened before the first listener is delivered first.
  Stream<TimerPayload> get taps async* {
    final buffered = _pendingTap;
    _pendingTap = null;
    if (buffered != null) yield buffered;
    yield* _taps.stream;
  }

  /// Route a timer body tap to [taps]. Public so tests and the shared
  /// reminder response path can use it.
  void handleNotificationResponse(NotificationResponse response) {
    final payload = decodeTimerPayload(response.payload);
    if (payload == null) return;
    if (_taps.hasListener) {
      if (!_taps.isClosed) _taps.add(payload);
    } else {
      _pendingTap ??= payload;
    }
  }

  /// Initialise the one notification plugin when reminders have not done so
  /// already. Skipped with an injected gateway (tests).
  Future<void> initialize() async {
    if (_gateway is! FlutterTimerGateway) return;
    if (reminderPluginInitialized) return;
    await initializeTimerPlugin(
      plugin: _plugin,
      onResponse: handleNotificationResponse,
    );
  }

  /// Reconcile the phone with the stored timers. Serialised: calls queue
  /// behind each other so a slow sync cannot interleave with the next.
  Future<TimerSyncReport> sync() {
    final run = _tail.then((_) => _syncNow());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<TimerSyncReport> _syncNow() async {
    try {
      return await _syncOnce();
    } catch (_) {
      timersFailed.value = true;
      rethrow;
    }
  }

  Future<TimerSyncReport> _syncOnce() async {
    await initialize();
    final List<CountdownTimer> stored = await TimerRepository(db, ctx).all();
    final DateTime now = ctx.clock().toUtc();
    final SettingsRepository settings = SettingsRepository(db, ctx);
    final String? rawShown = await settings.getString(timerLastShownKey);
    final Map<String, String> lastShown = _decodeShown(rawShown);

    var failed = 0;
    var exactAllowed = true;
    try {
      exactAllowed = await _gateway.canScheduleExact();
    } catch (_) {
      exactAllowed = false;
      failed++;
    }

    // While notifications are off nothing can be shown, and a countdown that
    // never appeared must not count as one the user swiped away.
    var canNotify = true;
    try {
      canNotify = await _gateway.canNotify();
    } catch (_) {
      failed++;
    }

    List<PhoneNotification> pending = const <PhoneNotification>[];
    List<PhoneNotification> active = const <PhoneNotification>[];
    try {
      pending = await _gateway.pendingNotifications();
    } catch (_) {
      failed++;
    }
    try {
      active = await _gateway.activeNotifications();
    } catch (_) {
      failed++;
    }

    final pendingOurs = <String, Map<TimerNotice, List<_Seen>>>{};
    final activeOurs = <String, Map<TimerNotice, List<_Seen>>>{};
    final usedIds = <int>{};
    for (final n in pending) {
      usedIds.add(n.id);
      final p = decodeTimerPayload(n.payload);
      if (p != null) _remember(pendingOurs, p, n);
    }
    for (final n in active) {
      usedIds.add(n.id);
      final p = decodeTimerPayload(n.payload);
      if (p != null) _remember(activeOurs, p, n);
    }

    final storedById = {for (final t in stored) t.id: t};
    final sorted = List<CountdownTimer>.of(stored)
      ..sort((a, b) => a.id.compareTo(b.id));
    final ids = <String, _TimerIds>{};
    for (final t in sorted) {
      ids[t.id] = _TimerIds(
        run: _pickId(
          t.id,
          TimerNotice.run,
          preferActive: true,
          pendingOurs: pendingOurs,
          activeOurs: activeOurs,
          usedIds: usedIds,
        ),
        done: _pickId(
          t.id,
          TimerNotice.done,
          preferActive: false,
          pendingOurs: pendingOurs,
          activeOurs: activeOurs,
          usedIds: usedIds,
        ),
        late: _pickId(
          t.id,
          TimerNotice.late,
          preferActive: false,
          pendingOurs: pendingOurs,
          activeOurs: activeOurs,
          usedIds: usedIds,
        ),
      );
    }

    final toCancel = <int>{};
    final toShow = <_Show>[];
    final toSchedule = <TimerAlarmRequest>[];
    final nextPosted = <String, String>{};
    final nextShown = Map<String, String>.from(lastShown);
    var kept = 0;

    // Timers that vanished from the setting lose everything.
    final goneTimerIds = <String>{
      ...pendingOurs.keys,
      ...activeOurs.keys,
    }.where((id) => !storedById.containsKey(id));
    for (final timerId in goneTimerIds) {
      for (final kind in TimerNotice.values) {
        for (final s in _entries(pendingOurs, timerId, kind)) {
          toCancel.add(s.id);
        }
        for (final s in _entries(activeOurs, timerId, kind)) {
          toCancel.add(s.id);
        }
      }
      nextShown.remove(timerId);
    }

    for (final t in sorted) {
      final _TimerIds tid = ids[t.id]!;
      final TimerPhase phase = t.phaseAt(now);
      final String title = t.name.isEmpty ? 'Timer' : t.name;
      final String finishedTitle = t.name.isEmpty
          ? 'Timer finished'
          : '${t.name} timer finished';

      void handleRun(TimerNotificationRequest req, String signature) {
        final activeRuns = _entries(activeOurs, t.id, TimerNotice.run);
        final pendingRuns = _entries(pendingOurs, t.id, TimerNotice.run);
        for (final s in activeRuns) {
          if (s.id != req.id) toCancel.add(s.id);
        }
        for (final s in pendingRuns) {
          toCancel.add(s.id);
        }
        if (!canNotify) {
          nextShown.remove(t.id);
          return;
        }
        var matches = false;
        var activeDiffers = false;
        for (final s in activeRuns) {
          if (s.id != req.id) continue;
          activeDiffers = true;
          if (s.payload.signature == signature) matches = true;
        }
        if (matches) {
          kept++;
          nextPosted[t.id] = signature;
          nextShown[t.id] = signature;
          return;
        }
        final bool shouldShow =
            activeDiffers ||
            !_reconciled ||
            (_posted[t.id] != signature && lastShown[t.id] != signature);
        if (shouldShow) {
          toShow.add(_Show(t.id, signature, req));
        } else {
          // Swiped away and nothing changed: leave it gone.
          kept++;
        }
      }

      void handleAlarm({
        required TimerNotice notice,
        required int chosen,
        required bool wanted,
        TimerAlarmRequest? request,
      }) {
        final pendingAlarms = _entries(pendingOurs, t.id, notice);
        final activeAlarms = _entries(activeOurs, t.id, notice);
        for (final s in pendingAlarms) {
          if (s.id != chosen) toCancel.add(s.id);
        }
        for (final s in activeAlarms) {
          if (s.id != chosen) toCancel.add(s.id);
        }
        if (!wanted) {
          for (final s in pendingAlarms) {
            if (s.id == chosen) toCancel.add(s.id);
          }
          for (final s in activeAlarms) {
            if (s.id == chosen) toCancel.add(s.id);
          }
          return;
        }
        final TimerAlarmRequest req = request!;
        var matches = false;
        for (final s in pendingAlarms) {
          if (s.id == chosen && _sameAlarm(s, req)) matches = true;
        }
        if (matches) {
          kept++;
          return;
        }
        // An alarm that already fired for an older end is stale.
        for (final s in activeAlarms) {
          if (s.id == chosen) toCancel.add(s.id);
        }
        toSchedule.add(req);
      }

      switch (phase) {
        case TimerPhase.running:
          final DateTime end = t.endsAtUtc!.toUtc();
          final String signature = _signature(t, phase);
          final String endText = 'Ended at ${_clockAt(ctx, end)}';
          final int leftMs = math.max(1, t.leftAt(now).inMilliseconds);
          handleRun(
            TimerNotificationRequest(
              id: tid.run,
              title: title,
              body: 'Ends at ${_clockAt(ctx, end)}',
              payload: timerPayload(
                timerId: t.id,
                notice: TimerNotice.run,
                atMillis: end.millisecondsSinceEpoch,
                name: t.name,
                signature: signature,
                exact: exactAllowed,
              ),
              paused: false,
              whenMillis: end.millisecondsSinceEpoch,
              leftMillis: leftMs,
            ),
            signature,
          );
          handleAlarm(
            notice: TimerNotice.done,
            chosen: tid.done,
            wanted: true,
            request: TimerAlarmRequest(
              id: tid.done,
              kind: TimerAlarmKind.ring,
              title: finishedTitle,
              body: endText,
              payload: timerPayload(
                timerId: t.id,
                notice: TimerNotice.done,
                atMillis: end.millisecondsSinceEpoch,
                name: t.name,
                signature: signature,
                exact: exactAllowed,
              ),
              fireAtUtc: end,
              zone: ctx.zoneName,
              exact: exactAllowed,
            ),
          );
          final DateTime lateAt = end.add(timerLateDelay);
          handleAlarm(
            notice: TimerNotice.late,
            chosen: tid.late,
            wanted: true,
            request: TimerAlarmRequest(
              id: tid.late,
              kind: TimerAlarmKind.late,
              title: finishedTitle,
              body: endText,
              payload: timerPayload(
                timerId: t.id,
                notice: TimerNotice.late,
                atMillis: end.millisecondsSinceEpoch,
                name: t.name,
                signature: signature,
                exact: exactAllowed,
              ),
              fireAtUtc: lateAt,
              zone: ctx.zoneName,
              exact: exactAllowed,
            ),
          );
        case TimerPhase.paused:
          final String signature = _signature(t, phase);
          final Duration left = t.leftAt(now);
          handleRun(
            TimerNotificationRequest(
              id: tid.run,
              title: title,
              body: 'Paused, ${_durationText(left)} left',
              payload: timerPayload(
                timerId: t.id,
                notice: TimerNotice.run,
                atMillis: now.millisecondsSinceEpoch,
                name: t.name,
                signature: signature,
                exact: exactAllowed,
              ),
              paused: true,
              whenMillis: now.millisecondsSinceEpoch,
              leftMillis: math.max(1, left.inMilliseconds),
            ),
            signature,
          );
          handleAlarm(
            notice: TimerNotice.done,
            chosen: tid.done,
            wanted: false,
          );
          handleAlarm(
            notice: TimerNotice.late,
            chosen: tid.late,
            wanted: false,
          );
        case TimerPhase.finished:
          // Leave its ring alone; only the countdown has no place.
          for (final s in _entries(pendingOurs, t.id, TimerNotice.run)) {
            toCancel.add(s.id);
          }
          for (final s in _entries(activeOurs, t.id, TimerNotice.run)) {
            toCancel.add(s.id);
          }
          nextShown.remove(t.id);
        case TimerPhase.cancelled:
          for (final kind in TimerNotice.values) {
            for (final s in _entries(pendingOurs, t.id, kind)) {
              toCancel.add(s.id);
            }
            for (final s in _entries(activeOurs, t.id, kind)) {
              toCancel.add(s.id);
            }
          }
          nextShown.remove(t.id);
      }
    }

    nextShown.removeWhere(
      (id, _) =>
          !storedById.containsKey(id) || !storedById[id]!.isActiveAt(now),
    );

    var cancelled = 0;
    var shown = 0;
    var scheduled = 0;
    for (final id in toCancel) {
      try {
        await _gateway.cancelNotification(id);
        cancelled++;
      } catch (_) {
        failed++;
      }
    }
    for (final show in toShow) {
      try {
        await _gateway.showNotification(show.request);
        shown++;
        nextPosted[show.timerId] = show.signature;
        nextShown[show.timerId] = show.signature;
      } catch (_) {
        failed++;
      }
    }
    for (final request in toSchedule) {
      try {
        await _gateway.scheduleAlarm(request);
        scheduled++;
      } catch (_) {
        failed++;
      }
    }

    _posted
      ..clear()
      ..addAll(nextPosted);

    final String encodedShown = _encodeShown(nextShown);
    if (encodedShown != _encodeShown(lastShown)) {
      try {
        await settings.setString(
          timerLastShownKey,
          encodedShown,
          who: 'aurora',
        );
      } catch (_) {
        failed++;
      }
    }

    final report = TimerSyncReport(
      kept: kept,
      shown: shown,
      scheduled: scheduled,
      cancelled: cancelled,
      failed: failed,
      exactAllowed: exactAllowed,
    );
    lastReport = report;
    timersFailed.value = failed > 0;
    _reconciled = true;
    return report;
  }

  /// Release resources. Call when the app is done with timers (tests).
  Future<void> dispose() async {
    await _taps.close();
  }

  /// Forget what this process saw showing, so the next sync posts the running
  /// timers again. Used after "Put a copy back" cancelled every alarm.
  void resetShown() {
    _posted.clear();
    _reconciled = false;
  }

  static int _pickId(
    String timerId,
    TimerNotice notice, {
    required bool preferActive,
    required Map<String, Map<TimerNotice, List<_Seen>>> pendingOurs,
    required Map<String, Map<TimerNotice, List<_Seen>>> activeOurs,
    required Set<int> usedIds,
  }) {
    final pending = _entries(pendingOurs, timerId, notice);
    final active = _entries(activeOurs, timerId, notice);
    final ordered = preferActive
        ? <_Seen>[...active, ...pending]
        : <_Seen>[...pending, ...active];
    if (ordered.isNotEmpty) {
      usedIds.add(ordered.first.id);
      return ordered.first.id;
    }
    final suffix = switch (notice) {
      TimerNotice.run => 'run',
      TimerNotice.done => 'done',
      TimerNotice.late => 'late',
    };
    var id = ReminderScheduler.stableId('timer:$timerId:$suffix');
    while (usedIds.contains(id)) {
      id = (id + 1) & 0x3fffffff;
      if (id == 0) id = 1;
    }
    usedIds.add(id);
    return id;
  }

  static void _remember(
    Map<String, Map<TimerNotice, List<_Seen>>> index,
    TimerPayload payload,
    PhoneNotification notification,
  ) {
    index
        .putIfAbsent(payload.timerId, () => {})
        .putIfAbsent(payload.notice, () => [])
        .add(_Seen(notification, payload));
  }

  static List<_Seen> _entries(
    Map<String, Map<TimerNotice, List<_Seen>>> index,
    String timerId,
    TimerNotice notice,
  ) => index[timerId]?[notice] ?? const <_Seen>[];

  static bool _sameAlarm(_Seen seen, TimerAlarmRequest want) {
    final TimerPayload? p = decodeTimerPayload(want.payload);
    if (p == null) return false;
    return seen.payload.timerId == p.timerId &&
        seen.payload.notice == p.notice &&
        seen.payload.atMillis == p.atMillis &&
        seen.payload.name == p.name &&
        seen.payload.signature == p.signature &&
        seen.payload.exact == p.exact &&
        seen.notification.title == want.title &&
        seen.notification.body == want.body;
  }

  static String _signature(CountdownTimer t, TimerPhase phase) {
    final String name = t.name;
    if (phase == TimerPhase.paused) {
      return 'pause:${t.total.inMilliseconds}:${t.pausedLeft!.inMilliseconds}:$name';
    }
    return 'run:${t.total.inMilliseconds}:${t.endsAtUtc!.millisecondsSinceEpoch}:$name';
  }

  static String _clockAt(AppClock ctx, DateTime utc) =>
      clockText(minuteOfDayInZone(utc.toUtc(), ctx.zoneName, ctx.zones));

  static String _durationText(Duration left) {
    // Rounded up, as the card in Talk does.
    final int totalSeconds = math.max(0, (left.inMilliseconds / 1000).ceil());
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final String mm = minutes.toString().padLeft(2, '0');
      return '$hours:$mm:$ss';
    }
    return '$minutes:$ss';
  }

  static Map<String, String> _decodeShown(String? raw) {
    if (raw == null || raw.isEmpty) return <String, String>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      return {
        for (final MapEntry<dynamic, dynamic> e in decoded.entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      };
    } on FormatException {
      return <String, String>{};
    }
  }

  static String _encodeShown(Map<String, String> shown) {
    final keys = shown.keys.toList()..sort();
    return jsonEncode({for (final k in keys) k: shown[k]});
  }
}
