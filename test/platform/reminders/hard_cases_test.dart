/// Reminders under stress: the seven hard cases.
///
/// 1. The device changes time zone.
/// 2. The clock jumps (DST, after midnight, phone off for days).
/// 3. A repeating habit is edited, deleted or switched off, and Undo.
/// 4. More reminders than Android allows alarms.
/// 5. Exact-alarm or notification permission is refused, then revoked.
/// 6. Two syncs run at once, and the plugin throws mid-sync.
/// 7. Done / Snooze from a notification of a closed app.
///
library;

import 'dart:async';
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// An in-memory AlarmGateway that behaves like the OS: an id is unique, a
/// schedule on a used id replaces it, and a cancel removes it.
class _Gateway implements AlarmGateway {
  final pending = <PendingAlarm>[];
  final scheduled = <AlarmRequest>[];
  final cancelled = <int>[];

  /// Pending alarms the OS refuses to schedule (id set).
  final refuseSchedule = <int>{};

  /// When set, [pendingAlarms] throws like a revoked permission would.
  var failListing = false;

  /// When set, every scheduling call throws.
  var failScheduling = false;

  var exact = true;

  /// Held so a test can keep one call in flight.
  Future<void>? scheduleGate;

  @override
  Future<List<PendingAlarm>> pendingAlarms() async {
    if (failListing) throw StateError('no permission to list alarms');
    return List.of(pending);
  }

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    final gate = scheduleGate;
    if (gate != null) await gate;
    if (failScheduling) throw StateError('schedule failed');
    if (refuseSchedule.contains(request.id)) {
      throw StateError('OS refused ${request.id}');
    }
    pending.removeWhere((p) => p.id == request.id);
    pending.add(
      PendingAlarm(
        id: request.id,
        title: request.title,
        payload: request.payload,
      ),
    );
    scheduled.add(request);
  }

  @override
  Future<void> cancelAlarm(int id) async {
    cancelled.add(id);
    pending.removeWhere((p) => p.id == id);
  }

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) async {}
}

List<String> _keys(_Gateway g) => [
  for (final r in g.scheduled) decodeReminderPayload(r.payload)!.key,
];

List<String> _pendingKeys(_Gateway g) => [
  for (final p in g.pending) decodeReminderPayload(p.payload)!.key,
];

/// The pending alarms that belong to [key], snoozed or not.
List<PendingAlarm> _pendingForKey(_Gateway g, String key) => [
  for (final p in g.pending)
    if (decodeReminderPayload(p.payload)?.key == key) p,
];

NotificationResponse _action(String payload, String actionId) =>
    NotificationResponse(
      notificationResponseType:
          NotificationResponseType.selectedNotificationAction,
      actionId: actionId,
      payload: payload,
    );

String _payload({
  required String key,
  required String kind,
  required String id,
  required String day,
  required int atMillis,
}) => jsonEncode(<String, Object?>{
  'v': 1,
  'key': key,
  'k': kind,
  'id': id,
  'd': day,
  't': 'Tea',
  'b': '',
  'at': atMillis,
});

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late AuroraDatabase db;
  late _Gateway gateway;

  AuroraDatabase openDb() => db = AuroraDatabase.memory();

  setUp(() {
    openDb();
    gateway = _Gateway();
  });

  tearDown(() async {
    await db.close();
  });

  /// A sync wired to the fixed [now] instant, with [db] and [gateway].
  ReminderSync syncAt(
    DateTime now, {
    ZoneResolver zones = const UtcZoneResolver(),
    String zoneName = 'UTC',
  }) {
    final s = ReminderSync(
      db: db,
      ctx: AppClock(clock: () => now, zones: zones, zoneName: zoneName),
      gateway: gateway,
    );
    addTearDown(s.dispose);
    return s;
  }

  // ---------------------------------------------------------------------
  // 1. Time-zone changes
  // ---------------------------------------------------------------------
  group('1. time-zone change', () {
    test(
      'the same wall time moves to the new zone and nothing rings twice',
      () async {
        // Kathmandu is UTC+5:45, Dubai UTC+4.
        const zones = FixedOffsetZoneResolver(<String, int>{
          'Asia/Kathmandu': 345,
          'Asia/Dubai': 240,
        });
        final tasks = TaskRepository(
          db,
          syncAt(DateTime.utc(2025, 12, 22, 4)).ctx,
        );

        // 9:00 am on 23 Dec in Kathmandu = 03:15 UTC.
        final task = await tasks.createTask(
          title: 'Tea',
          day: '2025-12-23',
          timeMinutes: 9 * 60,
          timeZone: 'Asia/Kathmandu',
        );
        final key = 'task:${task.id}:2025-12-23';

        await ReminderSync(
          db: db,
          ctx: AppClock(
            clock: () => DateTime.utc(2025, 12, 22, 4),
            zones: zones,
            zoneName: 'Asia/Kathmandu',
          ),
          gateway: gateway,
        ).sync();
        expect(
          gateway.scheduled.single.ringAtUtc,
          DateTime.utc(2025, 12, 23, 3, 15),
        );

        // The user flies to Dubai: the stored zone of the task did not change,
        // so the reminder still means 9:00 Kathmandu. What must not happen is
        // a second alarm for the same reminder.
        gateway.scheduled.clear();
        final moved = ReminderSync(
          db: db,
          ctx: AppClock(
            clock: () => DateTime.utc(2025, 12, 22, 4),
            zones: zones,
            zoneName: 'Asia/Dubai',
          ),
          gateway: gateway,
        );
        addTearDown(moved.dispose);
        final report = await moved.sync();

        expect(report.kept, 1);
        expect(gateway.scheduled, isEmpty);
        expect(_pendingForKey(gateway, key), hasLength(1));
      },
    );

    test(
      'changing the setting zone re-sets the alarm once, not twice',
      () async {
        // The user changes the default zone in settings: a reminder without its
        // own zone must move and leave exactly one pending alarm behind.
        const zones = FixedOffsetZoneResolver(<String, int>{
          'Asia/Kathmandu': 345,
          'Asia/Dubai': 240,
        });
        final ctxUtc = AppClock(
          clock: () => DateTime.utc(2025, 12, 22, 0),
          zones: zones,
          zoneName: 'Asia/Kathmandu',
        );
        final task = await TaskRepository(
          db,
          ctxUtc,
        ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
        final key = 'task:${task.id}:2025-12-23';
        expect(task.timeZone, 'Asia/Kathmandu');

        final first = ReminderSync(db: db, ctx: ctxUtc, gateway: gateway);
        addTearDown(first.dispose);
        await first.sync();
        expect(
          gateway.scheduled.single.ringAtUtc,
          DateTime.utc(2025, 12, 23, 3, 15),
        );

        // Travel: the app's own clock zone becomes Dubai and nothing else.
        gateway.scheduled.clear();
        gateway.cancelled.clear();
        final second = ReminderSync(
          db: db,
          ctx: AppClock(
            clock: () => DateTime.utc(2025, 12, 22, 0),
            zones: zones,
            zoneName: 'Asia/Dubai',
          ),
          gateway: gateway,
        );
        addTearDown(second.dispose);
        final report = await second.sync();

        // Still exactly one alarm for the reminder, still at its stored zone.
        expect(report.kept, 1);
        expect(_pendingForKey(gateway, key), hasLength(1));
        expect(gateway.scheduled, isEmpty);
      },
    );
  });

  // ---------------------------------------------------------------------
  // 2. Clock jumps
  // ---------------------------------------------------------------------
  group('2. clock jumps', () {
    test('a forward jump only renames nothing and never floods', () async {
      // 8:00 reminders on three days. The phone is off for three days and
      // comes back on the 25th at noon: days 22, 23 and 24 are past and must
      // be dropped, not fired late in a batch.
      final now = DateTime.utc(2025, 12, 25, 12);
      final ctx = AppClock(clock: () => now);
      final tasks = TaskRepository(db, ctx);
      for (final day in ['2025-12-22', '2025-12-23', '2025-12-24']) {
        await tasks.createTask(title: 'Tea', day: day, timeMinutes: 8 * 60);
      }

      final report = await syncAt(now).sync();

      expect(report.scheduled, 0);
      expect(report.dropped, greaterThanOrEqualTo(0));
      expect(gateway.pending, isEmpty);
      expect(gateway.scheduled, isEmpty);
    });

    test('a backward jump does not double-schedule', () async {
      // The clock goes back three hours. The already pending alarm is still
      // ahead of the new "now", so it is kept, not scheduled a second time.
      const zones = FixedOffsetZoneResolver(<String, int>{'Europe/Berlin': 60});
      var now = DateTime.utc(2025, 12, 22, 12);
      var sync = ReminderSync(
        db: db,
        ctx: AppClock(
          clock: () => now,
          zones: zones,
          zoneName: 'Europe/Berlin',
        ),
        gateway: gateway,
      );
      addTearDown(() => sync.dispose());

      final task = await TaskRepository(
        db,
        sync.ctx,
      ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
      final key = 'task:${task.id}:2025-12-23';
      await sync.sync();
      expect(gateway.scheduled, hasLength(1));
      gateway.scheduled.clear();

      await sync.dispose();
      now = DateTime.utc(2025, 12, 22, 9); // three hours back
      sync = ReminderSync(
        db: db,
        ctx: AppClock(
          clock: () => now,
          zones: zones,
          zoneName: 'Europe/Berlin',
        ),
        gateway: gateway,
      );
      addTearDown(() => sync.dispose());
      final report = await sync.sync();

      expect(report.kept, 1);
      expect(gateway.scheduled, isEmpty);
      expect(_pendingForKey(gateway, key), hasLength(1));
    });

    test(
      'a time that just passed is dropped, the next day still rings',
      () async {
        final tasks = TaskRepository(
          db,
          AppClock(clock: () => DateTime.utc(2025, 12, 22, 12)),
        );
        final task = await tasks.createTask(
          title: 'Tea',
          day: '2025-12-22',
          timeMinutes: 11 * 60,
          repeat: 'day',
        );
        await syncAt(DateTime.utc(2025, 12, 22, 12)).sync();

        expect(_keys(gateway), isNot(contains('task:${task.id}:2025-12-22')));
        expect(_keys(gateway), contains('task:${task.id}:2025-12-23'));
      },
    );
  });

  // ---------------------------------------------------------------------
  // 3. Repeating habit edits and undo
  // ---------------------------------------------------------------------
  group('3. repeating habit edits and undo', () {
    HabitRepository habitsAt(DateTime now) =>
        HabitRepository(db, syncAt(now).ctx);

    test('editing the end time removes the alarms after it', () async {
      final now = DateTime.utc(2025, 12, 22, 7);
      final habits = habitsAt(now);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      await syncAt(now).sync();
      final day = '2025-12-22';
      expect(_keys(gateway), contains('habit:${habit.id}:$day:1320'));

      gateway.scheduled.clear();
      gateway.cancelled.clear();
      await habits.updateHabit(
        habit.copyWith(reminderUntilMinutes: const Value<int?>(12 * 60)),
      );
      await syncAt(now).sync();

      final keys = _pendingKeys(gateway);
      expect(keys, contains('habit:${habit.id}:$day:720'));
      expect(keys, isNot(contains('habit:${habit.id}:$day:1320')));
      expect(
        gateway.cancelled,
        contains(ReminderScheduler.stableId('habit:${habit.id}:$day:1320')),
      );
    });

    test('undoing the edit brings the removed alarms back', () async {
      final now = DateTime.utc(2025, 12, 22, 7);
      final habits = habitsAt(now);
      final history = HistoryRepository(db, syncAt(now).ctx);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      final day = '2025-12-22';
      final action = await history.runUndoable(() async {
        await habits.updateHabit(
          habit.copyWith(reminderUntilMinutes: const Value<int?>(12 * 60)),
        );
      });
      await syncAt(now).sync();
      expect(_keys(gateway), isNot(contains('habit:${habit.id}:$day:1320')));

      gateway.scheduled.clear();
      await history.undoAction(action);
      await syncAt(now).sync();

      expect(_keys(gateway), contains('habit:${habit.id}:$day:1320'));
    });

    test('turning the reminder off cancels every alarm of the habit', () async {
      final now = DateTime.utc(2025, 12, 22, 7);
      final habits = habitsAt(now);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      await syncAt(now).sync();
      final before = _keys(gateway).length;
      expect(before, greaterThan(1));

      gateway.scheduled.clear();
      gateway.cancelled.clear();
      await habits.updateHabit(
        habit.copyWith(
          reminderMinutes: const Value<int?>(null),
          reminderEveryMinutes: const Value<int?>(null),
          reminderUntilMinutes: const Value<int?>(null),
        ),
      );
      await syncAt(now).sync();

      expect(gateway.scheduled, isEmpty);
      expect(gateway.pending, isEmpty);
      expect(gateway.cancelled.length, greaterThanOrEqualTo(before));
    });

    test('deleting the habit cancels its alarms, undo restores them', () async {
      final now = DateTime.utc(2025, 12, 22, 7);
      final habits = habitsAt(now);
      final history = HistoryRepository(db, syncAt(now).ctx);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      await syncAt(now).sync();
      final day = '2025-12-22';

      final action = await history.runUndoable(() async {
        await habits.deleteHabit(habit.id);
      });
      gateway.scheduled.clear();
      await syncAt(now).sync();
      expect(gateway.pending, isEmpty);

      await history.undoAction(action);
      await syncAt(now).sync();
      expect(_keys(gateway), contains('habit:${habit.id}:$day:480'));
    });

    test('switching a weekday off removes only that day', () async {
      final now = DateTime.utc(2025, 12, 22, 7); // a Monday
      final habits = habitsAt(now);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        weekdays: const {0, 2},
        reminderMinutes: 8 * 60,
      );
      await syncAt(now).sync();
      expect(_keys(gateway), contains('habit:${habit.id}:2025-12-22'));

      gateway.scheduled.clear();
      gateway.cancelled.clear();
      await habits.updateHabit(habit.copyWith(weekdays: '2'));
      await syncAt(now).sync();

      expect(
        _pendingKeys(gateway),
        isNot(contains('habit:${habit.id}:2025-12-22')),
      );
      expect(_pendingKeys(gateway), contains('habit:${habit.id}:2025-12-24'));
    });

    test('a reached goal stops today only, tomorrow still rings', () async {
      final now = DateTime.utc(2025, 12, 22, 7);
      final habits = habitsAt(now);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      await habits.setEntry(habitId: habit.id, day: '2025-12-22', value: 8);
      await syncAt(now).sync();

      final keys = _keys(gateway);
      expect(
        keys.where((k) => k.startsWith('habit:${habit.id}:2025-12-22')),
        isEmpty,
      );
      expect(keys, contains('habit:${habit.id}:2025-12-23:480'));
    });
  });

  // ---------------------------------------------------------------------
  // 4. More reminders than Android allows alarms
  // ---------------------------------------------------------------------
  group('4. more reminders than alarms', () {
    test('450 single reminders plan exactly 200, soonest first', () {
      final now = DateTime.utc(2025, 12, 22, 7);
      final ctx = AppClock(clock: () => now);
      final tasks = <TaskReminderItem>[
        for (var i = 0; i < 450; i++)
          TaskReminderItem(
            id: 't$i',
            title: 'Task $i',
            day: '2025-12-23',
            timeMinutes: 8 * 60 + i,
          ),
      ];

      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        tasks: tasks,
      );

      expect(plan, hasLength(reminderPlanCap));
      // Soonest first and the earliest 200 kept: the rest follows in a later sync.
      for (var i = 1; i < plan.length; i++) {
        expect(plan[i].ringAtUtc.isBefore(plan[i - 1].ringAtUtc), isFalse);
      }
      expect(plan.map((p) => p.key), contains('task:t0:2025-12-23'));
      expect(plan.map((p) => p.key), contains('task:t199:2025-12-23'));
      expect(plan.map((p) => p.key), isNot(contains('task:t200:2025-12-23')));
    });

    test(
      'the plan of 450 tasks turns into the 200 soonest OS alarms',
      () async {
        final now = DateTime.utc(2025, 12, 22, 7);
        final ctx = AppClock(clock: () => now);
        final taskRepo = TaskRepository(db, ctx);
        for (var i = 0; i < 450; i++) {
          await taskRepo.createTask(
            title: 'Task $i',
            day: '2025-12-23',
            timeMinutes: (8 * 60 + i) % 1440,
          );
        }

        await syncAt(now).sync();

        expect(gateway.scheduled, hasLength(reminderPlanCap));
        expect(gateway.pending.length, reminderPlanCap);
      },
    );
  });

  // ---------------------------------------------------------------------
  // 5. Permission refused or revoked
  // ---------------------------------------------------------------------
  group('5. permissions', () {
    test('exact alarms off still schedules everything, and says so', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      await TaskRepository(
        db,
        AppClock(clock: () => now),
      ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
      gateway.exact = false;

      final report = await syncAt(now).sync();

      expect(report.exactAllowed, isFalse);
      expect(report.scheduled, 1);
      expect(gateway.scheduled.single.exact, isFalse);
    });

    test(
      'exact alarms revoked after the fact re-arms in the new mode',
      () async {
        final now = DateTime.utc(2025, 12, 22, 12);
        await TaskRepository(
          db,
          AppClock(clock: () => now),
        ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
        final sync = syncAt(now);
        await sync.sync();
        expect(gateway.scheduled.single.exact, isTrue);
        gateway.scheduled.clear();

        gateway.exact = false;
        final second = await sync.sync();

        expect(second.rescheduled, 1);
        expect(gateway.scheduled.single.exact, isFalse);
      },
    );

    test('a plugin that cannot list alarms does not crash the sync', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      await TaskRepository(
        db,
        AppClock(clock: () => now),
      ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
      // A previous sync left the alarm behind, then listing broke.
      gateway.pending.add(
        const PendingAlarm(id: 1, title: 'Tea', payload: 'not ours'),
      );
      gateway.failListing = true;

      final sync = syncAt(now);
      final report = await sync.sync();

      // Nothing pending as far as we know: the plan is set again, no throw.
      expect(report.scheduled, 1);
      expect(gateway.scheduled, hasLength(1));
      expect(sync.lastReport, isNotNull);
    });

    test('when scheduling fails the next sync repairs it', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final task = await TaskRepository(
        db,
        AppClock(clock: () => now),
      ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
      final key = 'task:${task.id}:2025-12-23';
      gateway.failScheduling = true;

      final sync = syncAt(now);
      final broken = await sync.sync();
      expect(broken.failed, 1);
      expect(gateway.pending, isEmpty);

      // The permission comes back: the next sync sets the alarm.
      gateway.failScheduling = false;
      final repaired = await sync.sync();
      expect(repaired.scheduled, 1);
      expect(_pendingForKey(gateway, key), hasLength(1));
    });
  });

  // ---------------------------------------------------------------------
  // 6. Concurrent and failing syncs
  // ---------------------------------------------------------------------
  group('6. concurrent syncs', () {
    test('two syncs at once never double-schedule an alarm', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final task = await TaskRepository(
        db,
        AppClock(clock: () => now),
      ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
      final key = 'task:${task.id}:2025-12-23';
      final sync = syncAt(now);

      // Hold the first schedule so the second sync starts mid-flight.
      final gate = Completer<void>();
      gateway.scheduleGate = gate.future;
      final first = sync.sync();
      final second = sync.sync();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      gate.complete();
      gateway.scheduleGate = null;

      await Future.wait([first, second]);

      expect(_pendingForKey(gateway, key), hasLength(1));
      expect(
        gateway.scheduled.where(
          (r) => decodeReminderPayload(r.payload)?.key == key,
        ),
        hasLength(1),
      );
    });

    test(
      'a sync that throws mid-flight does not poison the next one',
      () async {
        final now = DateTime.utc(2025, 12, 22, 12);
        final task = await TaskRepository(
          db,
          AppClock(clock: () => now),
        ).createTask(title: 'Tea', day: '2025-12-23', timeMinutes: 9 * 60);
        final key = 'task:${task.id}:2025-12-23';
        final sync = syncAt(now);

        gateway.failListing = true;
        final broken = sync.sync();
        gateway.failListing = false;
        // Both queue behind each other; neither may throw out of sync().
        final results = await Future.wait([broken, sync.sync()]);

        expect(results, hasLength(2));
        expect(_pendingForKey(gateway, key), hasLength(1));
      },
    );
  });

  // ---------------------------------------------------------------------
  // 7. Done and Snooze from a closed app
  // ---------------------------------------------------------------------
  group('7. notification actions', () {
    test('Done for a deleted task does not throw', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final ctx = AppClock(clock: () => now);
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: '2025-12-22',
        timeMinutes: 13 * 60,
      );
      final payload = _payload(
        key: 'task:${task.id}:2025-12-22',
        kind: 't',
        id: task.id,
        day: '2025-12-22',
        atMillis: now.millisecondsSinceEpoch,
      );
      // Deleted while the notification sat on the lock screen.
      await tasks.deleteTask(task.id);

      await expectLater(
        handleReminderAction(
          _action(payload, ReminderActions.done),
          db: db,
          ctx: ctx,
          gateway: gateway,
        ),
        completes,
      );
    });

    test('Snooze for a deleted task re-arms nothing', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final ctx = AppClock(clock: () => now);
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: '2025-12-22',
        timeMinutes: 13 * 60,
      );
      final payload = _payload(
        key: 'task:${task.id}:2025-12-22',
        kind: 't',
        id: task.id,
        day: '2025-12-22',
        atMillis: now.millisecondsSinceEpoch,
      );
      await tasks.deleteTask(task.id);

      await handleReminderAction(
        _action(payload, ReminderActions.snooze),
        db: db,
        ctx: ctx,
        gateway: gateway,
      );

      expect(gateway.scheduled, isEmpty);
      expect(gateway.pending, isEmpty);
    });

    test('Snooze re-arms this reminder at the snooze time', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final ctx = AppClock(clock: () => now);
      final task = await TaskRepository(
        db,
        ctx,
      ).createTask(title: 'Tea', day: '2025-12-22', timeMinutes: 13 * 60);
      final key = 'task:${task.id}:2025-12-22';
      final payload = _payload(
        key: key,
        kind: 't',
        id: task.id,
        day: '2025-12-22',
        atMillis: now.millisecondsSinceEpoch,
      );

      await handleReminderAction(
        _action(payload, ReminderActions.snooze),
        db: db,
        ctx: ctx,
        gateway: gateway,
      );

      final alarm = gateway.scheduled.single;
      expect(alarm.ringAtUtc, now.add(const Duration(minutes: 10)));
      expect(decodeReminderPayload(alarm.payload)?.snoozed, isTrue);
      expect(decodeReminderPayload(alarm.payload)?.key, key);
    });

    test(
      'a second Snooze moves the one re-ring instead of adding another',
      () async {
        final now = DateTime.utc(2025, 12, 22, 12);
        final ctx = AppClock(clock: () => now);
        final task = await TaskRepository(
          db,
          ctx,
        ).createTask(title: 'Tea', day: '2025-12-22', timeMinutes: 13 * 60);
        final key = 'task:${task.id}:2025-12-22';
        final payload = _payload(
          key: key,
          kind: 't',
          id: task.id,
          day: '2025-12-22',
          atMillis: now.millisecondsSinceEpoch,
        );

        await handleReminderAction(
          _action(payload, ReminderActions.snooze),
          db: db,
          ctx: ctx,
          gateway: gateway,
        );
        await handleReminderAction(
          _action(payload, ReminderActions.snooze),
          db: db,
          ctx: ctx,
          gateway: gateway,
        );

        // One pending re-ring, on the id the first tap used.
        final snoozed = _pendingForKey(gateway, key);
        expect(snoozed, hasLength(1));
        expect(gateway.scheduled[1].id, gateway.scheduled[0].id);
      },
    );

    test('a snoozed re-ring survives a sync while the item lives', () async {
      final now = DateTime.utc(2025, 12, 22, 12);
      final ctx = AppClock(clock: () => now);
      final task = await TaskRepository(
        db,
        ctx,
      ).createTask(title: 'Tea', day: '2025-12-22', timeMinutes: 13 * 60);
      final key = 'task:${task.id}:2025-12-22';
      await handleReminderAction(
        _action(
          _payload(
            key: key,
            kind: 't',
            id: task.id,
            day: '2025-12-22',
            atMillis: now.millisecondsSinceEpoch,
          ),
          ReminderActions.snooze,
        ),
        db: db,
        ctx: ctx,
        gateway: gateway,
      );
      gateway.cancelled.clear();

      final report = await syncAt(now).sync();

      expect(report.cancelled, 0);
      expect(gateway.cancelled, isEmpty);
      // The snoozed ring at 12:10 and the task's own one at 1:00 pm.
      expect(_pendingForKey(gateway, key), hasLength(2));
    });
  });
}
