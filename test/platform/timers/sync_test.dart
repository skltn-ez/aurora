import 'dart:async';
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';
import 'fake_gateway.dart';

/// In-memory reminder gateway, for the cross-feature isolation tests.
class FakeReminderGateway implements AlarmGateway {
  final List<PendingAlarm> pending = <PendingAlarm>[];
  final List<int> cancelled = <int>[];
  final List<AlarmRequest> scheduled = <AlarmRequest>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => List.of(pending);

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    scheduled.add(request);
    pending.add(
      PendingAlarm(
        id: request.id,
        title: request.title,
        payload: request.payload,
      ),
    );
  }

  @override
  Future<void> cancelAlarm(int id) async {
    cancelled.add(id);
    pending.removeWhere((p) => p.id == id);
  }

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) async {}
}

void main() {
  late Env env;
  late TimerRepository repo;
  late FakeTimerGateway gateway;
  late TimerSync sync;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    repo = TimerRepository(env.db, env.ctx);
    gateway = FakeTimerGateway();
    sync = TimerSync(db: env.db, ctx: env.ctx, gateway: gateway);
  });

  tearDown(() async {
    await sync.dispose();
    await env.close();
  });

  Future<CountdownTimer> running({
    String name = 'Microwave',
    Duration length = const Duration(minutes: 20),
  }) => repo.start(length: length, name: name);

  group('running timers', () {
    test(
      'first sync shows a countdown and sets the ring and follow-up',
      () async {
        final timer = await running();
        final end = timer.endsAtUtc!;

        final report = await sync.sync();

        expect(report.shown, 1);
        expect(report.scheduled, 2);
        expect(report.failed, 0);
        expect(report.exactAllowed, isTrue);

        final notice = gateway.shown.single;
        expect(notice.id, ReminderScheduler.stableId('timer:${timer.id}:run'));
        expect(notice.title, 'Microwave');
        expect(notice.body, 'Ends at 9:20 am');
        expect(notice.paused, isFalse);
        expect(notice.whenMillis, end.millisecondsSinceEpoch);
        expect(notice.leftMillis, const Duration(minutes: 20).inMilliseconds);
        final payload = decodeTimerPayload(notice.payload)!;
        expect(payload.timerId, timer.id);
        expect(payload.notice, TimerNotice.run);

        final ring = gateway.scheduled.firstWhere(
          (a) => a.kind == TimerAlarmKind.ring,
        );
        expect(ring.id, ReminderScheduler.stableId('timer:${timer.id}:done'));
        expect(ring.fireAtUtc, end);
        expect(ring.title, 'Microwave timer finished');
        expect(ring.body, 'Ended at 9:20 am');
        expect(ring.exact, isTrue);

        final late = gateway.scheduled.firstWhere(
          (a) => a.kind == TimerAlarmKind.late,
        );
        expect(late.id, ReminderScheduler.stableId('timer:${timer.id}:late'));
        expect(late.fireAtUtc, end.add(const Duration(minutes: 2)));
        expect(late.title, 'Microwave timer finished');
        expect(late.body, 'Ended at 9:20 am');
      },
    );

    test('an unnamed timer says Timer', () async {
      await running(name: '');
      await sync.sync();
      expect(gateway.shown.single.title, 'Timer');
      expect(gateway.scheduled.first.title, 'Timer finished');
    });

    test('an unchanged timer is not shown or scheduled again', () async {
      await running();
      await sync.sync();
      gateway.shown.clear();
      gateway.scheduled.clear();

      final report = await sync.sync();

      expect(report.shown, 0);
      expect(report.scheduled, 0);
      expect(report.kept, 3);
      expect(gateway.shown, isEmpty);
      expect(gateway.scheduled, isEmpty);
    });

    test(
      'a swiped notification does not come back while nothing changed',
      () async {
        await running();
        await sync.sync();
        gateway.active.clear();
        gateway.shown.clear();

        final report = await sync.sync();

        expect(report.shown, 0);
        expect(gateway.shown, isEmpty);
        expect(gateway.active, isEmpty);
      },
    );

    test('a countdown hidden by the off switch shows once it is on', () async {
      await running();
      gateway.notify = false;
      final off = await sync.sync();
      expect(off.shown, 0);
      expect(gateway.shown, isEmpty);
      expect(off.scheduled, 2);

      gateway.notify = true;
      final on = await sync.sync();
      expect(on.shown, 1);
      expect(gateway.shown.single.paused, isFalse);
    });

    test('a changed timer is shown again and its alarms move', () async {
      final timer = await running();
      await sync.sync();
      gateway.shown.clear();
      gateway.scheduled.clear();
      gateway.active.clear();

      await repo.addTime(timer.id, const Duration(minutes: 1));
      final report = await sync.sync();

      expect(report.shown, 1);
      expect(report.scheduled, 2);
      expect(gateway.shown.single.body, 'Ends at 9:21 am');
      final ring = gateway.scheduled.firstWhere(
        (a) => a.kind == TimerAlarmKind.ring,
      );
      expect(ring.fireAtUtc, timer.endsAtUtc!.add(const Duration(minutes: 1)));
    });

    test('a missing countdown is shown again after a restart', () async {
      await running();
      await sync.sync();
      final restarted = TimerSync(db: env.db, ctx: env.ctx, gateway: gateway);
      addTearDown(restarted.dispose);
      gateway.active.clear();
      gateway.shown.clear();

      final report = await restarted.sync();

      expect(report.shown, 1);
      expect(gateway.shown, hasLength(1));
    });

    test('an active countdown found after a restart is adopted', () async {
      await running();
      await sync.sync();
      final restarted = TimerSync(db: env.db, ctx: env.ctx, gateway: gateway);
      addTearDown(restarted.dispose);

      final report = await restarted.sync();

      expect(report.shown, 0);
      expect(gateway.shown, hasLength(1));
    });

    test('a timer whose end passed leaves its ring alone', () async {
      await running(length: const Duration(minutes: 5));
      await sync.sync();
      gateway.cancelled.clear();
      gateway.scheduled.clear();

      env.clock.advance(const Duration(minutes: 6));
      final report = await sync.sync();

      expect(report.scheduled, 0);
      final doneId = ReminderScheduler.stableId(
        'timer:${(await repo.all()).single.id}:done',
      );
      final lateId = ReminderScheduler.stableId(
        'timer:${(await repo.all()).single.id}:late',
      );
      expect(gateway.cancelled, isNot(contains(doneId)));
      expect(gateway.cancelled, isNot(contains(lateId)));
      expect(
        gateway.pending.map((n) => n.id),
        containsAll(<int>[doneId, lateId]),
      );
    });

    test('a cancelled timer loses everything', () async {
      final timer = await running();
      await sync.sync();
      await repo.cancel(timer.id);
      gateway.cancelled.clear();

      final report = await sync.sync();

      final runId = ReminderScheduler.stableId('timer:${timer.id}:run');
      final doneId = ReminderScheduler.stableId('timer:${timer.id}:done');
      final lateId = ReminderScheduler.stableId('timer:${timer.id}:late');
      expect(gateway.cancelled, containsAll(<int>[runId, doneId, lateId]));
      expect(report.cancelled, greaterThanOrEqualTo(3));
      expect(gateway.pending, isEmpty);
      expect(gateway.active, isEmpty);
    });

    test('inexact scheduling falls back when exact alarms are off', () async {
      gateway.exact = false;
      await running();
      final report = await sync.sync();
      expect(report.exactAllowed, isFalse);
      expect(gateway.scheduled.every((a) => !a.exact), isTrue);
    });

    test('ids probe past an id already in use', () async {
      final timer = await running();
      final runId = ReminderScheduler.stableId('timer:${timer.id}:run');
      gateway.pending.add(
        PhoneNotification(id: runId, payload: jsonEncode({'other': true})),
      );

      await sync.sync();

      expect(gateway.shown.single.id, isNot(runId));
      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending.any((n) => n.id == runId), isTrue);
    });

    test('one refusal does not stop the other timers', () async {
      final a = await running(name: 'A');
      final b = await running(name: 'B');
      final aRun = ReminderScheduler.stableId('timer:${a.id}:run');
      gateway.failIds.add(aRun);

      final report = await sync.sync();

      expect(report.failed, greaterThan(0));
      expect(
        gateway.shown.single.id,
        ReminderScheduler.stableId('timer:${b.id}:run'),
      );
      expect(gateway.scheduled, hasLength(4));
    });

    test('a failing sync sets timersFailed until a good one', () async {
      addTearDown(() => timersFailed.value = false);
      timersFailed.value = false;
      await running();
      gateway.failIds.add(
        ReminderScheduler.stableId('timer:${(await repo.all()).single.id}:run'),
      );

      await sync.sync();
      expect(timersFailed.value, isTrue);

      gateway.failIds.clear();
      await sync.sync();
      expect(timersFailed.value, isFalse);
    });

    test('calls are serialised', () async {
      await running();
      gateway.gate = Completer<void>();
      final first = sync.sync();
      final second = sync.sync();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(gateway.log.where((e) => e == 'pending').length, 1);
      gateway.gate!.complete();
      await first;
      await second;
      expect(gateway.log.where((e) => e == 'pending').length, 2);
    });

    test('the phone-only setting remembers what was shown', () async {
      await running();
      await sync.sync();
      final raw = await env.settings.getString(SettingKeys.timerLastShown);
      expect(raw, isNotNull);
      expect(raw, contains('run:'));
    });
  });

  group('paused timers', () {
    test('pausing cancels the ring and shows a still notification', () async {
      final timer = await running();
      await sync.sync();
      await repo.pause(timer.id);
      gateway.shown.clear();
      gateway.scheduled.clear();
      gateway.cancelled.clear();

      final report = await sync.sync();

      expect(report.shown, 1);
      final notice = gateway.shown.single;
      expect(notice.paused, isTrue);
      expect(notice.body, 'Paused, 20:00 left');
      expect(notice.title, 'Microwave');

      final doneId = ReminderScheduler.stableId('timer:${timer.id}:done');
      final lateId = ReminderScheduler.stableId('timer:${timer.id}:late');
      expect(gateway.cancelled, containsAll(<int>[doneId, lateId]));
      expect(gateway.scheduled, isEmpty);
    });
  });

  group('foreign notifications', () {
    test('a reminder alarm is never cancelled or adopted', () async {
      await running();
      const reminderPayload =
          '{"v":1,"key":"task:a:2025-12-22","k":"t","id":"a","d":"2025-12-22","t":"Tea","b":"","at":1}';
      gateway.pending.add(
        const PhoneNotification(id: 4242, payload: reminderPayload),
      );

      await sync.sync();

      expect(gateway.cancelled, isNot(contains(4242)));
      expect(gateway.pending.any((n) => n.id == 4242), isTrue);
    });

    test('the reminder scheduler leaves a timer alarm alone', () async {
      final reminderGateway = FakeReminderGateway();
      final timerId = ReminderScheduler.stableId('timer:t1:done');
      reminderGateway.pending.add(
        PendingAlarm(
          id: timerId,
          title: 'Tea timer finished',
          payload: timerPayload(
            timerId: 't1',
            notice: TimerNotice.done,
            atMillis: 1,
            name: 'Tea',
            signature: 'run:1:2:Tea',
            exact: true,
          ),
        ),
      );

      final scheduler = ReminderScheduler(reminderGateway);
      await scheduler.sync(
        const <PlannedReminder>[],
        now: DateTime.utc(2025, 12, 22, 9),
        exactAllowed: true,
      );

      expect(reminderGateway.cancelled, isEmpty);
      expect(reminderGateway.pending.single.id, timerId);
    });
  });

  group('body taps', () {
    test('a timer tap is buffered until a listener arrives', () async {
      final timer = await running();
      await sync.sync();
      final raw = gateway.shown.single.payload;
      sync.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: raw,
        ),
      );

      final tap = await sync.taps.first;
      expect(tap.timerId, timer.id);
      expect(tap.notice, TimerNotice.run);
    });
  });
}
