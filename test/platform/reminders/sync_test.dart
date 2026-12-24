import 'dart:async';
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory AlarmGateway for ReminderSync tests.
class FakeGateway implements AlarmGateway {
  final pending = <PendingAlarm>[];
  final scheduled = <AlarmRequest>[];
  final cancelled = <int>[];
  final shown =
      <
        ({
          int id,
          String title,
          String body,
          String payload,
          String snoozeLabel,
        })
      >[];
  var exact = true;
  Object? pendingError;
  Object? scheduleError;
  Object? showError;
  Object? exactError;

  @override
  Future<List<PendingAlarm>> pendingAlarms() async {
    if (pendingError != null) throw pendingError!;
    return List.of(pending);
  }

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    if (scheduleError != null) throw scheduleError!;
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
  Future<bool> canScheduleExact() async {
    if (exactError != null) throw exactError!;
    return exact;
  }

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) async {
    if (showError != null) throw showError!;
    shown.add((
      id: id,
      title: title,
      body: body,
      payload: payload,
      snoozeLabel: snoozeLabel,
    ));
  }
}

String _payload({
  required String key,
  required String kind,
  required String refId,
  required String day,
}) => jsonEncode({
  'v': 1,
  'key': key,
  'k': kind,
  'id': refId,
  'd': day,
  't': 'Tea',
  'b': '',
  'at': 1,
});

NotificationResponse _response(String payload, {String? actionId}) =>
    NotificationResponse(
      notificationResponseType: actionId == null
          ? NotificationResponseType.selectedNotification
          : NotificationResponseType.selectedNotificationAction,
      actionId: actionId,
      payload: payload,
    );

void main() {
  const day = '2025-12-22';
  final now = DateTime.utc(2025, 12, 22, 12);
  late AuroraDatabase db;
  late AppClock ctx;
  late FakeGateway gateway;
  late ReminderSync sync;

  setUp(() {
    remindersFailed.value = false;
    db = AuroraDatabase.memory();
    ctx = AppClock(clock: () => now);
    gateway = FakeGateway();
    sync = ReminderSync(db: db, ctx: ctx, gateway: gateway);
  });

  tearDown(() async {
    await sync.dispose();
    await db.close();
  });

  group('notification taps', () {
    test(
      'a tap before anyone listens is kept for the first listener',
      () async {
        sync.handleNotificationResponse(
          _response(
            _payload(key: 'task:a:$day', kind: 't', refId: 'a', day: day),
          ),
        );
        final first = await sync.taps.first;
        expect(first.key, 'task:a:$day');
        expect(first.refId, 'a');
      },
    );

    test('only the first early tap is kept', () async {
      sync.handleNotificationResponse(
        _response(
          _payload(key: 'task:a:$day', kind: 't', refId: 'a', day: day),
        ),
      );
      sync.handleNotificationResponse(
        _response(
          _payload(key: 'task:b:$day', kind: 't', refId: 'b', day: day),
        ),
      );
      expect((await sync.taps.first).key, 'task:a:$day');
    });

    test('taps while listening flow straight through', () async {
      final it = StreamIterator(sync.taps);
      addTearDown(it.cancel);
      // No buffered tap: the first moveNext pends until a live tap. Give
      // the async* wrapper a moment to subscribe to the broadcast stream.
      final pending = it.moveNext();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      sync.handleNotificationResponse(
        _response(
          _payload(key: 'task:c:$day', kind: 't', refId: 'c', day: day),
        ),
      );
      expect(await pending, isTrue);
      expect(it.current.key, 'task:c:$day');
    });
  });

  group('done from a notification', () {
    test('is recorded as the user, not aurora', () async {
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: day,
        timeMinutes: 13 * 60,
      );
      await handleReminderAction(
        _response(
          _payload(
            key: 'task:${task.id}:$day',
            kind: 't',
            refId: task.id,
            day: day,
          ),
          actionId: ReminderActions.done,
        ),
        db: db,
        ctx: ctx,
      );
      final fresh = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(task.id))).getSingle();
      expect(fresh.done, isTrue);
      final logs = await db.select(db.changeLogs).get();
      expect(logs.last.who, 'user');
      expect(logs.last.summary, contains('Finished'));
    });

    test('a habit check-off is recorded as the user too', () async {
      final habits = HabitRepository(db, ctx);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'check',
        reminderMinutes: 9 * 60,
      );
      await handleReminderAction(
        _response(
          _payload(
            key: 'habit:${habit.id}:$day',
            kind: 'h',
            refId: habit.id,
            day: day,
          ),
          actionId: ReminderActions.done,
        ),
        db: db,
        ctx: ctx,
      );
      final entry = await habits.entryOn(habit.id, day);
      expect(entry?.value, 1);
      final logs = await db.select(db.changeLogs).get();
      expect(logs.last.who, 'user');
    });
  });

  group('sync', () {
    test('a done item loses its snoozed re-ring and shown id', () async {
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: day,
        timeMinutes: 13 * 60,
      );
      final key = 'task:${task.id}:$day';
      await sync.sync();
      final mainId = ReminderScheduler.stableId(key);
      expect(gateway.scheduled.single.id, mainId);

      // The alarm fired: it is gone from pending, only the snoozed re-ring
      // remains scheduled.
      gateway.pending.clear();
      final decoded = decodeReminderPayload(gateway.scheduled.single.payload)!;
      gateway.pending.add(
        PendingAlarm(
          id: 555,
          title: 'Tea',
          payload: snoozeReminderPayload(
            decoded,
            ringAtMillis: now
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch,
          ),
        ),
      );

      await tasks.setDone(task.id, day, true);
      final report = await sync.sync();

      expect(report.cancelled, greaterThanOrEqualTo(1));
      expect(gateway.cancelled, contains(555));
      // The fired notification's id and the snooze id are cancelled even
      // though nothing pending carries them any more.
      expect(gateway.cancelled, contains(mainId));
      expect(
        gateway.cancelled,
        contains(ReminderScheduler.stableId('$key:snz')),
      );
      expect(gateway.pending, isEmpty);
    });

    test('an item whose time merely passed keeps its snooze re-ring', () async {
      final tasks = TaskRepository(db, ctx);
      // 11:00 today: the start is already past, so no plan entry is
      // produced — but the item is alive, so a snoozed re-ring must survive.
      final task = await tasks.createTask(
        title: 'Toast',
        day: day,
        timeMinutes: 11 * 60,
      );
      final key = 'task:${task.id}:$day';
      await sync.sync(); // nothing scheduled: the start is already past
      expect(gateway.scheduled, isEmpty);

      final decoded = decodeReminderPayload(
        reminderPayload(
          PlannedReminder(
            key: key,
            kind: ReminderKind.task,
            refId: task.id,
            day: day,
            title: 'Toast',
            body: '',
            ringAtUtc: now.subtract(const Duration(minutes: 50)),
            zone: 'UTC',
            snoozeLabel: 'Snooze 10 min',
            automatic: false,
          ),
        ),
      )!;
      gateway.pending.add(
        PendingAlarm(
          id: 556,
          title: 'Toast',
          payload: snoozeReminderPayload(
            decoded,
            ringAtMillis: now
                .add(const Duration(minutes: 30))
                .millisecondsSinceEpoch,
          ),
        ),
      );

      await sync.sync();
      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending.single.id, 556);
    });

    test('a snooze set before midnight survives a sync after it', () async {
      final task = await TaskRepository(
        db,
        ctx,
      ).createTask(title: 'Late tea', day: '2025-12-21', timeMinutes: 23 * 60);
      gateway.pending.add(
        PendingAlarm(
          id: 557,
          title: 'Late tea',
          payload: snoozeReminderPayload(
            decodeReminderPayload(
              _payload(
                key: 'task:${task.id}:2025-12-21',
                kind: 't',
                refId: task.id,
                day: '2025-12-21',
              ),
            )!,
            ringAtMillis: now
                .add(const Duration(minutes: 5))
                .millisecondsSinceEpoch,
          ),
        ),
      );
      await sync.sync();
      expect(gateway.cancelled, isEmpty);
      expect(gateway.scheduled, isEmpty);
    });

    test('exact permission change re-arms pending alarms, persisted', () async {
      final tasks = TaskRepository(db, ctx);
      await tasks.createTask(title: 'Tea', day: day, timeMinutes: 13 * 60);

      await sync.sync();
      expect(gateway.scheduled.single.exact, isTrue);

      // The user revokes exact alarms: pending alarms must be re-set
      // inexact.
      gateway.exact = false;
      final second = await sync.sync();
      expect(second.rescheduled, 1);
      expect(gateway.scheduled.last.exact, isFalse);

      // A restart must remember the mode that is actually pending: grant
      // exact alarms again and a fresh ReminderSync on the same database
      // still re-arms everything.
      gateway.exact = true;
      final rebooted = ReminderSync(db: db, ctx: ctx, gateway: gateway);
      addTearDown(rebooted.dispose);
      final third = await rebooted.sync();
      expect(third.rescheduled, 1);
      expect(gateway.scheduled.last.exact, isTrue);
    });
  });

  group('sync failures', () {
    test('a sync error sets remindersFailed and rethrows', () async {
      gateway.exactError = StateError('cannot read permission');
      await expectLater(sync.sync(), throwsA(isA<StateError>()));
      expect(remindersFailed.value, isTrue);

      gateway.exactError = null;
      await sync.sync();
      expect(remindersFailed.value, isFalse);
    });

    test('an alarm failure sets remindersFailed until a good sync', () async {
      await TaskRepository(
        db,
        ctx,
      ).createTask(title: 'Tea', day: day, timeMinutes: 13 * 60);
      gateway.scheduleError = StateError('refused');
      final report = await sync.sync();
      expect(report.failed, greaterThan(0));
      expect(remindersFailed.value, isTrue);

      gateway.scheduleError = null;
      await sync.sync();
      expect(remindersFailed.value, isFalse);
    });

    test('the debounced watcher swallows a failed sync', () async {
      sync.startWatching();
      gateway.exactError = StateError('broken');
      await SettingsRepository(db, ctx).setString('testKey', 'one');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(remindersFailed.value, isTrue);
    });
  });

  group('failed notification actions', () {
    test('a failed Done shows a warning with the same details', () async {
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: day,
        timeMinutes: 13 * 60,
      );
      final payload = _payload(
        key: 'task:${task.id}:$day',
        kind: 't',
        refId: task.id,
        day: day,
      );
      final badClock = AppClock(clock: () => throw StateError('no clock'));
      await handleReminderAction(
        _response(payload, actionId: ReminderActions.done),
        db: db,
        ctx: badClock,
        gateway: gateway,
      );

      expect(gateway.shown, hasLength(1));
      final shown = gateway.shown.single;
      expect(shown.title, "Couldn't mark this done");
      expect(shown.body, 'Tea');
      expect(shown.payload, payload);
      expect(shown.snoozeLabel, 'Snooze 10 min');
      expect(shown.id, ReminderScheduler.stableId('task:${task.id}:$day'));
    });

    test('a failed Snooze shows a warning with the snooze label', () async {
      final tasks = TaskRepository(db, ctx);
      final task = await tasks.createTask(
        title: 'Tea',
        day: day,
        timeMinutes: 13 * 60,
      );
      await SettingsRepository(db, ctx).setInt(SettingKeys.snoozeMinutes, 15);
      gateway.scheduleError = StateError('refused');
      final payload = _payload(
        key: 'task:${task.id}:$day',
        kind: 't',
        refId: task.id,
        day: day,
      );
      await handleReminderAction(
        _response(payload, actionId: ReminderActions.snooze),
        db: db,
        ctx: ctx,
        gateway: gateway,
      );

      expect(gateway.shown, hasLength(1));
      final shown = gateway.shown.single;
      expect(shown.title, "Couldn't snooze this");
      expect(shown.body, 'Tea');
      expect(shown.payload, payload);
      expect(shown.snoozeLabel, 'Snooze 15 min');
    });

    test('a failing warning notification is swallowed', () async {
      final task = await TaskRepository(
        db,
        ctx,
      ).createTask(title: 'Tea', day: day, timeMinutes: 13 * 60);
      final payload = _payload(
        key: 'task:${task.id}:$day',
        kind: 't',
        refId: task.id,
        day: day,
      );
      gateway.scheduleError = StateError('refused');
      gateway.showError = StateError('no notification');
      await expectLater(
        handleReminderAction(
          _response(payload, actionId: ReminderActions.snooze),
          db: db,
          ctx: ctx,
          gateway: gateway,
        ),
        completes,
      );
    });

    test('a database failure counts too', () async {
      final broken = AuroraDatabase.memory();
      addTearDown(broken.close);
      await broken.customStatement('DROP TABLE tasks');
      final payload = _payload(
        key: 'task:a:$day',
        kind: 't',
        refId: 'a',
        day: day,
      );
      await handleReminderAction(
        _response(payload, actionId: ReminderActions.done),
        db: broken,
        ctx: ctx,
        gateway: gateway,
      );
      expect(gateway.shown, hasLength(1));
      expect(gateway.shown.single.title, "Couldn't mark this done");
    });
  });
}
