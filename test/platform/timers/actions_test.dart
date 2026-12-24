import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';
import 'fake_gateway.dart';

NotificationResponse _press(String payload, String actionId) =>
    NotificationResponse(
      notificationResponseType:
          NotificationResponseType.selectedNotificationAction,
      actionId: actionId,
      payload: payload,
    );

void main() {
  late Env env;
  late TimerRepository repo;
  late FakeTimerGateway gateway;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    repo = TimerRepository(env.db, env.ctx);
    gateway = FakeTimerGateway();
  });

  tearDown(() => env.close());

  Future<String> runningPayload({
    String name = 'Microwave',
    Duration length = const Duration(minutes: 20),
  }) async {
    await repo.start(length: length, name: name);
    final sync = TimerSync(db: env.db, ctx: env.ctx, gateway: gateway);
    await sync.sync();
    await sync.dispose();
    return gateway.shown.last.payload;
  }

  test('Pause changes the timer and shows the paused notification', () async {
    final payload = await runningPayload();
    gateway.shown.clear();

    await handleTimerAction(
      _press(payload, TimerActions.pause),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    final timer = (await repo.all()).single;
    expect(timer.phaseAt(env.ctx.now()), TimerPhase.paused);
    expect(gateway.shown.last.paused, isTrue);
    expect(gateway.shown.last.body, 'Paused, 20:00 left');
  });

  test('Resume starts the countdown again', () async {
    final payload = await runningPayload();
    await handleTimerAction(
      _press(payload, TimerActions.pause),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );
    final pausedPayload = gateway.shown.last.payload;
    gateway.shown.clear();

    await handleTimerAction(
      _press(pausedPayload, TimerActions.resume),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    final timer = (await repo.all()).single;
    expect(timer.phaseAt(env.ctx.now()), TimerPhase.running);
    expect(gateway.shown.last.paused, isFalse);
  });

  test('+1 min moves the end and re-schedules the ring', () async {
    final payload = await runningPayload();
    final before = (await repo.all()).single.endsAtUtc!;
    gateway.scheduled.clear();

    await handleTimerAction(
      _press(payload, TimerActions.addMinute),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    final after = (await repo.all()).single.endsAtUtc!;
    expect(after, before.add(const Duration(minutes: 1)));
    final ring = gateway.scheduled.firstWhere(
      (a) => a.kind == TimerAlarmKind.ring,
    );
    expect(ring.fireAtUtc, after);
  });

  test('Cancel removes every notification for the timer', () async {
    final payload = await runningPayload();

    await handleTimerAction(
      _press(payload, TimerActions.cancel),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    final timer = (await repo.all()).single;
    expect(timer.phaseAt(env.ctx.now()), TimerPhase.cancelled);
    expect(gateway.pending, isEmpty);
    expect(gateway.active, isEmpty);
  });

  test(
    'Stop on a finished timer dismisses the ring but keeps the timer',
    () async {
      final payload = await runningPayload(length: const Duration(minutes: 5));
      env.clock.advance(const Duration(minutes: 6));

      await handleTimerAction(
        _press(payload, TimerActions.stop),
        db: env.db,
        ctx: env.ctx,
        gateway: gateway,
      );

      final timer = (await repo.all()).single;
      expect(timer.phaseAt(env.ctx.now()), TimerPhase.finished);
      expect(gateway.pending, isEmpty);
      expect(gateway.active, isEmpty);
    },
  );

  test('a press for a timer that is gone only removes the notification', () async {
    const payload =
        '{"v":1,"tt":"timer","id":"gone","k":"d","at":1,"n":"Gone","sig":"s","ex":true}';
    gateway.pending.add(PhoneNotification(id: 77, payload: payload));

    await handleTimerAction(
      _press(payload, TimerActions.addMinute),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    expect(gateway.cancelled, contains(77));
    expect(gateway.failures, isEmpty);
    expect(gateway.shown, isEmpty);
  });

  test('a failure shows one warning notification', () async {
    final payload = await runningPayload();
    final timerId = (await repo.all()).single.id;
    gateway.failIds.add(ReminderScheduler.stableId('timer:$timerId:done'));

    await handleTimerAction(
      _press(payload, TimerActions.addMinute),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );

    expect(gateway.failures, ["Couldn't change this timer"]);
  });

  test('a failure that cannot show its warning still does not throw', () async {
    final payload = await runningPayload();
    gateway.failIds.add(ReminderScheduler.stableId('timer:x:done'));
    gateway.failFailure = true;

    await handleTimerAction(
      _press(payload, TimerActions.pause),
      db: env.db,
      ctx: env.ctx,
      gateway: gateway,
    );
  });

  test('the shared reminder entry point hands timer payloads over', () async {
    final payload = await runningPayload();

    await handleReminderAction(
      _press(payload, TimerActions.pause),
      db: env.db,
      ctx: env.ctx,
      timerGateway: gateway,
    );

    expect((await repo.all()).single.phaseAt(env.ctx.now()), TimerPhase.paused);
  });

  test('a timer payload is not mistaken for a reminder payload', () {
    final payload = timerPayload(
      timerId: 't1',
      notice: TimerNotice.run,
      atMillis: 1,
      name: '',
      signature: 's',
      exact: true,
    );
    expect(decodeReminderPayload(payload), isNull);
    expect(decodeTimerPayload(payload)?.timerId, 't1');
  });
}
