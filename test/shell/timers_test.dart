import 'package:aurora/data/data.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Polls real async work until [done] is true.
Future<void> _until(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final Stopwatch watch = Stopwatch()..start();
  while (!done() && watch.elapsed < timeout) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await settle(tester);
  }
}

Future<void> _mount(WidgetTester tester, ShellEnv env, Env data) async {
  await tester.runAsync(
    () => data.settings.setBool(ShellKeys.welcomeDone, true),
  );
  await tester.pumpWidget(
    AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
  );
  await settle(tester);
}

void _teardown(WidgetTester tester, Env data) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => data.close());
  });
}

void main() {
  test('the first running timer asks for notifications, once', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final FakePermissions perms = FakePermissions();
    final ShellEnv env = buildShellEnv(data, permissions: perms);
    await TimerRepository(
      data.db,
      data.ctx,
    ).start(length: const Duration(minutes: 5));

    await env.services.syncTimers();
    await env.services.syncTimers();

    expect(perms.notificationAsks, 1);
  });

  test('a good reminder sync does not hide a timer failure', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    addTearDown(() => timersFailed.value = false);
    timersFailed.value = false;
    final FakeTimerGateway gateway = FakeTimerGateway();
    final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
    await TimerRepository(
      data.db,
      data.ctx,
    ).start(length: const Duration(minutes: 5));
    gateway.failAll = true;

    await env.services.syncTimers();
    expect(timersFailed.value, isTrue);

    await env.services.syncReminders();
    expect(timersFailed.value, isTrue);
  });

  test('timers sync on resume', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final FakeTimerGateway gateway = FakeTimerGateway();
    final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
    await TimerRepository(
      data.db,
      data.ctx,
    ).start(length: const Duration(minutes: 5));

    await env.services.resume();

    expect(gateway.shown, isNotEmpty);
  });

  testWidgets('timers sync at start and when the stored timers change', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    final FakeTimerGateway gateway = FakeTimerGateway();
    final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
    await tester.runAsync(
      () => TimerRepository(
        data.db,
        data.ctx,
      ).start(length: const Duration(minutes: 5)),
    );

    await _mount(tester, env, data);
    await _until(tester, () => gateway.shown.isNotEmpty);
    expect(gateway.shown, isNotEmpty);

    await tester.runAsync(
      () => TimerRepository(
        data.db,
        data.ctx,
      ).start(length: const Duration(minutes: 10), name: 'Oven'),
    );
    await _until(tester, () => gateway.shown.length >= 2);
    expect(gateway.shown.length, greaterThanOrEqualTo(2));
  });

  testWidgets(
    'a timer body tap opens Talk through the reminder response path',
    (WidgetTester tester) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final FakeTimerGateway gateway = FakeTimerGateway();
      final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
      await tester.runAsync(
        () => TimerRepository(
          data.db,
          data.ctx,
        ).start(length: const Duration(minutes: 5)),
      );
      await _mount(tester, env, data);
      await _until(tester, () => gateway.shown.isNotEmpty);
      final String payload = gateway.shown.first.payload;

      env.services.reminders.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: payload,
        ),
      );
      await waitFor(tester, find.byType(TalkPage));

      expect(find.byType(TalkPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('a restore brings this phone\'s running timers back', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final FakeTimerGateway gateway = FakeTimerGateway();
    final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
    await TimerRepository(
      data.db,
      data.ctx,
    ).start(length: const Duration(minutes: 5), name: 'Restored');
    await env.services.syncTimers();
    expect(gateway.shown, hasLength(1));

    final String json = await ExportService(data.db, data.ctx).exportJson();
    gateway.shown.clear();
    gateway.active.clear();
    gateway.pending.clear();

    await env.data.putBack(json);

    expect(gateway.shown, hasLength(1));
    expect(gateway.shown.single.title, 'Restored');
  });

  testWidgets('Delete everything leaves no timer notification behind', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    final FakeTimerGateway gateway = FakeTimerGateway();
    final ShellEnv env = buildShellEnv(data, timerGateway: gateway);
    await tester.runAsync(
      () => TimerRepository(
        data.db,
        data.ctx,
      ).start(length: const Duration(minutes: 5)),
    );
    await _mount(tester, env, data);
    await _until(tester, () => gateway.shown.isNotEmpty);

    await tester.runAsync(() async {
      gateway.active.clear();
      gateway.pending.clear();
      gateway.shown.clear();
      await data.db.deleteEverything();
    });
    await env.services.syncTimers();

    expect(gateway.shown, isEmpty);
    expect(gateway.active, isEmpty);
    expect(gateway.pending, isEmpty);
  });
}
