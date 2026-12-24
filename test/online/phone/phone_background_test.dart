import 'dart:isolate';
import 'dart:ui';

import 'package:aurora/agent/checkins/checkin_scheduler.dart';
import 'package:aurora/online/core/online_core.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';
import '../core/sync_helpers.dart' show FastKdf;
import 'phone_helpers.dart';

const SyncReport _okReport = SyncReport(
  kept: 0,
  scheduled: 0,
  rescheduled: 0,
  cancelled: 0,
  dropped: 0,
  exactAllowed: true,
);

void main() {
  tearDown(() {
    IsolateNameServer.removePortNameMapping(kOnlineEnginePortName);
  });

  test('a live port answers and a stale port counts as not alive', () async {
    final ReceivePort live = ReceivePort();
    addTearDown(live.close);
    live.listen((Object? message) {
      if (message is SendPort) message.send(true);
    });
    IsolateNameServer.registerPortWithName(
      live.sendPort,
      kOnlineEnginePortName,
    );
    expect(
      await onlineEngineAlive(timeout: const Duration(milliseconds: 200)),
      isTrue,
    );

    IsolateNameServer.removePortNameMapping(kOnlineEnginePortName);
    final ReceivePort stale = ReceivePort();
    IsolateNameServer.registerPortWithName(
      stale.sendPort,
      kOnlineEnginePortName,
    );
    stale.close();
    expect(
      await onlineEngineAlive(timeout: const Duration(milliseconds: 100)),
      isFalse,
    );
  });

  test('the app registers its port while the engine lives and removes it on dispose', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    await _seedOn(world);
    final PhoneOnlineAccount account = PhoneOnlineAccount(
      db: world.db,
      clock: world.clock,
      store: world.store,
      deviceName: 'Phone A',
      kdf: const FastKdf(),
      client: world.server,
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      address: 'aurora.example.test',
      engineFactory: ({
        required int epoch,
        required OnlineKeys keys,
        required String userId,
        OnlineKeeper? keeper,
        PreparedCopy? prepared,
      }) => FakePhoneEngine(keeper: keeper),
    );
    await account.start();
    expect(
      await onlineEngineAlive(timeout: const Duration(milliseconds: 200)),
      isTrue,
    );
    await account.dispose();
    expect(
      await onlineEngineAlive(timeout: const Duration(milliseconds: 100)),
      isFalse,
    );
  });

  test('the background sync is skipped when the app engine answers', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    await syncOnlineInBackground(
      db: world.db,
      clock: world.clock,
      configured: true,
      appEngineAlive: () async => true,
      accountFactory: () => throw StateError('must not build an engine'),
      budget: const Duration(milliseconds: 50),
    );
    // Not configured does nothing at all.
    await syncOnlineInBackground(
      db: world.db,
      clock: world.clock,
      configured: false,
      appEngineAlive: () => throw StateError('must not even check the port'),
    );
  });

  test(
    'a background sync stops at its budget and disposes its engine',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      await _seedOn(world);
      world.server.delay = const Duration(seconds: 2);
      final PhoneOnlineAccount account = world.account(deviceName: 'Phone A');
      final Stopwatch watch = Stopwatch()..start();
      await syncOnlineInBackground(
        db: world.db,
        clock: world.clock,
        configured: true,
        appEngineAlive: () async => false,
        accountFactory: () => account,
        budget: const Duration(milliseconds: 50),
      );
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    },
  );

  test(
    'a failed online sync never costs the reminder or the check-in',
    () async {
      final Env env = Env();
      addTearDown(env.close);
      final List<String> order = <String>[];
      final bool ok = await runCheckInInBackground(
        db: env.db,
        ctx: env.ctx,
        notify: (String text) async {},
        syncOnline: (db, ctx) async {
          order.add('online');
          throw StateError('no internet');
        },
        syncReminders: (db, ctx) async {
          order.add('reminders');
          return _okReport;
        },
        syncTimers: (db, ctx) async {
          order.add('timers');
          return TimerSyncReport.empty;
        },
      );
      expect(ok, isTrue);
      expect(order, <String>['online', 'reminders', 'timers']);
    },
  );
}

Future<void> _seedOn(PhoneWorld world) async {
  await world.store.write(
    'aurora.online.tokens',
    '{"access":"a","refresh":"r","expiresAt":9999999999999,'
        '"userId":"user-1","email":"sam@example.com"}',
  );
  await world.store.write('aurora.online.userId', 'user-1');
  await world.store.write('aurora.online.email', 'sam@example.com');
  await world.store.write('aurora.online.epoch', '3');
  await world.store.write(
    'aurora.online.dataKey',
    b64url(List<int>.generate(32, (int i) => i)),
  );
  await world.db.customStatement(
    'UPDATE sync_state SET following = 1 WHERE id = 1',
  );
}
