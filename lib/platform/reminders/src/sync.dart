/// Wires the planner and scheduler to the database and the OS.
///
/// [ReminderSync] is the app's handle on reminders: call [initialize] once at
/// startup, [sync] whenever data changes (or rely on [startWatching]), and
/// [testReminder] from the settings "Test it" button. Permission prompts are
/// never triggered here — see [ReminderPermissions].
library;

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../data/data.dart';
import 'alarms.dart';
import 'actions.dart';
import 'event_groups.dart';
import 'local_notifications.dart';
import 'payload.dart';
import 'planner.dart';

/// Everything the planner needs, loaded from the database.
class _PlanInputs {
  const _PlanInputs({
    required this.settings,
    required this.tasks,
    required this.events,
    required this.habits,
  });

  final ReminderSettings settings;
  final List<TaskReminderItem> tasks;
  final List<EventReminderItem> events;
  final List<HabitReminderItem> habits;
}

/// Settings row remembering whether pending alarms were last set as exact
/// or inexact, so a permission change re-arms them in the new mode.
/// True while Aurora could not set its reminders on this phone. Today warns
/// about it, because a reminder that fails in silence is worse than none.
final ValueNotifier<bool> remindersFailed = ValueNotifier<bool>(false);

const String _exactModeKey = 'reminderExactAlarms';

class ReminderSync {
  ReminderSync({
    required this.db,
    required this.ctx,
    AlarmGateway? gateway,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _gateway =
           gateway ??
           FlutterAlarmGateway(plugin ?? FlutterLocalNotificationsPlugin()),
       _plugin = plugin ?? FlutterLocalNotificationsPlugin() {
    _scheduler = ReminderScheduler(_gateway);
  }

  final AuroraDatabase db;
  final AppClock ctx;
  final AlarmGateway _gateway;
  final FlutterLocalNotificationsPlugin _plugin;
  late final ReminderScheduler _scheduler;

  Future<void>? _initFuture;
  StreamSubscription<Set<TableUpdate>>? _watchSub;
  Timer? _watchDebounce;
  Future<void> _tail = Future.value();

  /// The report from the most recent [sync], for the UI (e.g. to show that
  /// reminders are only approximate because exact alarms are off).
  SyncReport? lastReport;

  final _taps = StreamController<ReminderPayload>.broadcast();

  /// A tap that arrived before anyone listened (e.g. the notification that
  /// launched the app). Broadcast streams drop events with no listener, so
  /// the first one is held here until [taps] is listened to.
  ReminderPayload? _pendingTap;

  /// Payloads of reminder notifications the user tapped (body tap, not an
  /// action). The app can use these to navigate to the reminded item. A tap
  /// that happened before the first listener is delivered first.
  Stream<ReminderPayload> get taps async* {
    final buffered = _pendingTap;
    _pendingTap = null;
    if (buffered != null) yield buffered;
    yield* _taps.stream;
  }

  /// A payload that is not a reminder (a timer notification, say) is handed
  /// to this callback, because the plugin allows only one response callback.
  void Function(NotificationResponse response)? onOtherResponse;

  /// Route one notification response (body tap or launch tap) to [taps].
  /// Public so tests and the launch-details path share it.
  void handleNotificationResponse(NotificationResponse response) {
    final payload = decodeReminderPayload(response.payload);
    if (payload == null) {
      onOtherResponse?.call(response);
      return;
    }
    if (_taps.hasListener) {
      if (!_taps.isClosed) _taps.add(payload);
    } else {
      // Keep the first tap; later ones before a listener are dropped.
      _pendingTap ??= payload;
    }
  }

  /// Initialise the notification plugin once. Idempotent. Skipped when a
  /// custom [AlarmGateway] was injected (tests): there is no real plugin to
  /// initialise and taps arrive through [handleNotificationResponse].
  Future<void> initialize() async {
    try {
      await (_initFuture ??= _initialize());
    } catch (_) {
      // Try again on the next sync instead of failing until a restart.
      _initFuture = null;
      remindersFailed.value = true;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    if (_gateway is! FlutterAlarmGateway) return;
    await initializeReminderPlugin(
      plugin: _plugin,
      onResponse: handleNotificationResponse,
      onBackgroundResponse: reminderBackgroundHandler,
    );
    // Tapping a notification while the app was terminated launches it; route
    // that tap the same way as a foreground tap.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      handleNotificationResponse(response);
    }
  }

  /// Recompute the plan and reconcile OS alarms with it. Serialised: calls
  /// queue behind each other so a slow sync cannot interleave with the next.
  Future<SyncReport> sync() {
    final run = _tail.then((_) => _syncNow());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<SyncReport> _syncNow() async {
    try {
      return await _syncOnce();
    } catch (_) {
      // Loading, planning or reading the pending alarms failed: the plan is
      // not on the phone either, so this is just as bad as an alarm the OS
      // refused. Rethrow so the caller still sees the error.
      remindersFailed.value = true;
      rethrow;
    }
  }

  Future<SyncReport> _syncOnce() async {
    await initialize();
    final inputs = await _loadInputs();
    final plan = planReminders(
      ctx: ctx,
      settings: inputs.settings,
      tasks: inputs.tasks,
      events: inputs.events,
      habits: inputs.habits,
    );
    // Keys whose item still exists, even when this occurrence's reminder
    // time has already passed. The scheduler keeps snoozed re-rings and
    // shown notifications for these; anything else that fell out of the
    // plan belongs to a done or deleted item and is cancelled fully.
    final activeKeys = <String>{
      for (final t in inputs.tasks)
        if (!t.done) 'task:${t.id}:${t.day}',
      for (final e in inputs.events) 'event:${e.id}:${e.day}',
    };
    for (final h in inputs.habits) {
      if (h.done) continue;
      final repeating =
          cleanHabitRepeat(h.reminderMinutes, h.everyMinutes, h.untilMinutes) !=
          null;
      for (final minute in habitReminderTimes(
        h.reminderMinutes,
        h.everyMinutes,
        h.untilMinutes,
      )) {
        activeKeys.add(
          repeating
              ? 'habit:${h.id}:${h.day}:$minute'
              : 'habit:${h.id}:${h.day}',
        );
      }
    }
    final exactAllowed = await _gateway.canScheduleExact();
    final settings = SettingsRepository(db, ctx);
    final storedMode = await settings.getString(_exactModeKey);
    final previousExact = storedMode == null ? null : storedMode == 'true';
    final report = await _scheduler.sync(
      plan,
      now: ctx.clock(),
      exactAllowed: exactAllowed,
      previousExactAllowed: previousExact,
      activeKeys: activeKeys,
    );
    if (previousExact != exactAllowed) {
      await settings.setString(_exactModeKey, '$exactAllowed', who: 'aurora');
    }
    lastReport = report;
    remindersFailed.value = report.failed > 0;
    return report;
  }

  /// Re-sync shortly after any reminder-relevant table changes. Call once at
  /// startup; [stopWatching] releases it.
  void startWatching() {
    if (_watchSub != null) return;
    _watchSub = db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.tasks,
            db.taskCompletions,
            db.habits,
            db.habitSteps,
            db.habitEntries,
            db.calendarEvents,
            db.settings,
          ]),
        )
        .listen((_) {
          _watchDebounce?.cancel();
          _debounceSync();
        });
  }

  void _debounceSync() {
    _watchDebounce = Timer(const Duration(milliseconds: 400), () {
      // A background sync may fail; remindersFailed already says so and the
      // next change retries. Swallow it so no error goes uncaught.
      unawaited(sync().catchError((Object _) => _emptyReport));
    });
  }

  static SyncReport get _emptyReport => const SyncReport(
    kept: 0,
    scheduled: 0,
    rescheduled: 0,
    cancelled: 0,
    dropped: 0,
    exactAllowed: false,
  );

  Future<void> stopWatching() async {
    _watchDebounce?.cancel();
    await _watchSub?.cancel();
    _watchSub = null;
  }

  /// Release resources (call when the app is done with reminders, e.g. in
  /// tests).
  Future<void> dispose() async {
    await stopWatching();
    await _taps.close();
  }

  /// The settings "Test it" button: show a reminder notification right now.
  Future<void> testReminder() async {
    await initialize();
    final settings = SettingsRepository(db, ctx);
    final snooze = await settings.getInt(
      SettingKeys.snoozeMinutes,
      fallback: 10,
    );
    await _gateway.showNow(
      id: ReminderScheduler.stableId(
        'test:${ctx.clock().millisecondsSinceEpoch}',
      ),
      title: 'Test reminder',
      body: 'This is how a reminder looks',
      payload: jsonEncode({'v': 1, 'test': true}),
      snoozeLabel: snoozeLabel(snooze),
    );
  }

  Future<_PlanInputs> _loadInputs() async {
    // From yesterday: a reminder snoozed before midnight still belongs to its
    // item. The planner drops anything whose time has passed.
    final fromDay = addDays(ctx.today(), -1);
    final toDay = addDays(ctx.today(), reminderHorizonDays);

    final rows = await db.select(db.settings).get();
    final byKey = {for (final s in rows) s.key: s.value};
    String str(String key, [String fallback = '']) => byKey[key] ?? fallback;
    int integer(String key, int fallback) =>
        int.tryParse(byKey[key] ?? '') ?? fallback;
    bool boolean(String key, bool fallback) =>
        byKey[key] == null ? fallback : byKey[key] == 'true';

    final settings = ReminderSettings(
      quietEnabled: boolean(SettingKeys.quietHours, true),
      quietFromMinutes: integer(SettingKeys.quietFromMinutes, 1320),
      quietToMinutes: integer(SettingKeys.quietToMinutes, 420),
      defaultReminderMinutes: integer(SettingKeys.defaultReminderMinutes, 540),
      snoozeMinutes: integer(SettingKeys.snoozeMinutes, 10),
      defaultZone: () {
        final z = str(SettingKeys.timeZone);
        return z.isEmpty ? ctx.zoneName : z;
      }(),
    );

    final taskRepo = TaskRepository(db, ctx);
    final occurrences = await taskRepo.occurrencesBetween(fromDay, toDay);
    final tasks = [
      for (final o in occurrences)
        if (!isSampleId(o.task.id))
          TaskReminderItem(
            id: o.task.id,
            title: o.task.title,
            day: o.day,
            timeMinutes: o.timeMinutes,
            timeZone: o.timeZone,
            leadMinutes: o.task.reminderLeadMinutes,
            done: o.done,
          ),
    ];

    // One reminder per real event: copies in several calendars merge here.
    final eventRows = await db.select(db.calendarEvents).get();
    final events = eventReminderItems(
      eventRows,
      ctx: ctx,
      fromDay: fromDay,
      toDay: toDay,
    );

    final habitRows = await db.select(db.habits).get();
    final remindedHabits = habitRows
        .where((h) => h.reminderMinutes != null && !isSampleId(h.id))
        .toList();
    final habitIds = {for (final h in remindedHabits) h.id};
    final entryRows = habitIds.isEmpty
        ? const <HabitEntry>[]
        : await (db.select(db.habitEntries)..where(
                (e) =>
                    e.day.isBiggerOrEqualValue(fromDay) &
                    e.day.isSmallerOrEqualValue(toDay) &
                    e.habitId.isIn(habitIds.toList()),
              ))
              .get();
    final entriesByKey = {
      for (final e in entryRows) '${e.habitId}:${e.day}': e,
    };
    final stepRows = habitIds.isEmpty
        ? const <HabitStep>[]
        : await (db.select(
            db.habitSteps,
          )..where((s) => s.habitId.isIn(habitIds.toList()))).get();
    final stepCounts = <String, int>{};
    for (final s in stepRows) {
      stepCounts[s.habitId] = (stepCounts[s.habitId] ?? 0) + 1;
    }

    final habits = <HabitReminderItem>[];
    for (final h in remindedHabits) {
      final planned = parseWeekdays(h.weekdays);
      for (var i = 0; i <= reminderHorizonDays + 1; i++) {
        final day = addDays(fromDay, i);
        if (!planned.contains(weekdayOf(day))) continue;
        final entry = entriesByKey['${h.id}:$day'];
        final repeating =
            cleanHabitRepeat(
              h.reminderMinutes,
              h.reminderEveryMinutes,
              h.reminderUntilMinutes,
            ) !=
            null;
        final done = HabitRepository.isDone(h, stepCounts[h.id] ?? 0, entry);
        final bool logged =
            entry != null &&
            (entry.value > 0 || (entry.doneSteps ?? '').isNotEmpty);
        final DateTime? lastLogAtUtc = logged
            ? DateTime.tryParse(entry.atUtc)?.toUtc()
            : null;
        habits.add(
          HabitReminderItem(
            id: h.id,
            name: h.name,
            day: day,
            reminderMinutes: h.reminderMinutes!,
            everyMinutes: h.reminderEveryMinutes,
            untilMinutes: h.reminderUntilMinutes,
            timeZone: h.timeZone,
            // A repeating check-off keeps reminding for the rest of the day:
            // every hour means every hour. Repeating count/steps still stop
            // once their goal is reached.
            done: repeating && h.kind == 'check' ? false : done,
            atMost: h.atMost,
            gapNudge: h.gapNudge,
            note: h.note,
            lastLogAtUtc: lastLogAtUtc,
          ),
        );
      }
    }

    return _PlanInputs(
      settings: settings,
      tasks: tasks,
      events: events,
      habits: habits,
    );
  }
}
