import 'dart:async';

import 'package:aurora/online/core/online_core.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:flutter_test/flutter_test.dart';

import 'phone_helpers.dart';

PreparedCopy _prepared(
  OnlineMove move, {
  int? epoch,
  List<int>? key,
  List<int>? salt,
}) => PreparedCopy(
  move: move,
  kdf: KdfInfo(rounds: 1000000, salt: salt ?? List<int>.filled(16, 9)),
  wrapped: 'wrapped',
  dataKey: key ?? List<int>.generate(32, (int i) => i + 1),
  epoch: epoch,
);

Future<void> _signIn(PhoneWorld world, PhoneOnlineAccount account) async {
  await account.start();
  await account.createLogin('sam@example.com', 'correct horse');
  world.server.confirm('sam@example.com');
  await account.signIn('sam@example.com', 'correct horse');
}

void main() {
  test(
    'a move returns once it starts and carries on after a restart',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PreparedCopy firstCopy = _prepared(OnlineMove.firstUpload);
      final Completer<void> uploadGate = Completer<void>();
      final PhoneOnlineAccount first = world.account(
        engineFactory:
            ({
              required int epoch,
              required OnlineKeys keys,
              required String userId,
              OnlineKeeper? keeper,
              PreparedCopy? prepared,
            }) => FakePhoneEngine(
              keeper: keeper,
              prepareOnUpload: firstCopy,
              uploadGate: uploadGate,
            ),
      );
      await _signIn(world, first);
      await first.startNewCopy('a long passphrase');
      expect(first.state.stage, OnlineStage.moving);
      expect(first.state.move, OnlineMove.firstUpload);

      await waitUntil(
        () async => world.store.data['aurora.online.prepared'] != null,
        reason: 'prepared copy kept',
      );
      // The app closes while the first upload is still running.
      await first.dispose();
      uploadGate.complete();

      final List<PreparedCopy?> seenPrepared = <PreparedCopy?>[];
      final List<FakePhoneEngine> engines = <FakePhoneEngine>[];
      final PhoneOnlineAccount next = world.account(
        engineFactory:
            ({
              required int epoch,
              required OnlineKeys keys,
              required String userId,
              OnlineKeeper? keeper,
              PreparedCopy? prepared,
            }) {
              seenPrepared.add(prepared);
              final FakePhoneEngine engine = FakePhoneEngine(
                keeper: keeper,
                carryKey: prepared?.dataKey,
              );
              engines.add(engine);
              return engine;
            },
      );
      await next.start();
      await waitUntil(
        () => next.state.stage == OnlineStage.synced,
        reason: 'carried on',
      );
      expect(seenPrepared.single?.move, OnlineMove.firstUpload);
      expect(engines.single.calls, contains('carryOn'));
      expect(world.store.data['aurora.online.epoch'], '1');
      expect(world.store.data['aurora.online.prepared'], isNull);
    },
  );

  test('a change of passphrase that was interrupted keeps the old live key for the carry-on', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final List<int> oldKey = List<int>.generate(32, (int i) => 40 + i);
    final List<int> newKey = List<int>.generate(32, (int i) => 80 + i);
    await world.store.write('aurora.online.tokens', '{"placeholder": true}');

    // A signed-in phone that closed in the middle of a new passphrase.
    await _seedSignedIn(world);
    final PreparedCopy prepared = _prepared(
      OnlineMove.newPassphrase,
      key: newKey,
      epoch: 12,
    );
    await world.store.write('aurora.online.epoch', '7');
    await world.store.write('aurora.online.dataKey', b64url(oldKey));
    await world.store.write('aurora.online.prepared', prepared.encode());

    int? builtEpoch;
    List<int>? builtKey;
    PreparedCopy? builtPrepared;
    final PhoneOnlineAccount account = world.account(
      engineFactory:
          ({
            required int epoch,
            required OnlineKeys keys,
            required String userId,
            OnlineKeeper? keeper,
            PreparedCopy? prepared,
          }) {
            builtEpoch = epoch;
            builtKey = keys.dataKey.bytes;
            builtPrepared = prepared;
            return FakePhoneEngine(keeper: keeper, carryKey: prepared?.dataKey);
          },
    );
    await account.start();
    await waitUntil(
      () => account.state.stage == OnlineStage.synced,
      reason: 'new passphrase carried on',
    );
    expect(builtEpoch, 7, reason: 'the old copy stays live until the commit');
    expect(builtKey, oldKey);
    expect(builtPrepared?.move, OnlineMove.newPassphrase);
    expect(world.store.data['aurora.online.epoch'], '1');
    expect(account.state.stage, OnlineStage.synced);
  });

  test('a first upload that had its epoch keeps the prepared copy', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    await _seedSignedIn(world);
    final PreparedCopy prepared = _prepared(OnlineMove.firstUpload, epoch: 4);
    await world.store.write('aurora.online.prepared', prepared.encode());
    PreparedCopy? builtPrepared;
    final PhoneOnlineAccount account = world.account(
      engineFactory:
          ({
            required int epoch,
            required OnlineKeys keys,
            required String userId,
            OnlineKeeper? keeper,
            PreparedCopy? prepared,
          }) {
            builtPrepared = prepared;
            return FakePhoneEngine(keeper: keeper, carryKey: prepared?.dataKey);
          },
    );
    await account.start();
    await waitUntil(
      () => account.state.stage == OnlineStage.synced,
      reason: 'carry on',
    );
    expect(builtPrepared?.epoch, 4);
    expect(builtPrepared?.move, OnlineMove.firstUpload);
  });

  test('closing during a join pulls again on the next start', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    await _seedSignedIn(world);
    await world.store.write('aurora.online.epoch', '3');
    await world.store.write(
      'aurora.online.dataKey',
      b64url(List<int>.generate(32, (int i) => i)),
    );
    await world.db.customStatement(
      'UPDATE sync_state SET following = 1 WHERE id = 1',
    );

    final List<FakePhoneEngine> engines = <FakePhoneEngine>[];
    final PhoneOnlineAccount account = world.account(
      engineFactory:
          ({
            required int epoch,
            required OnlineKeys keys,
            required String userId,
            OnlineKeeper? keeper,
            PreparedCopy? prepared,
          }) {
            final FakePhoneEngine engine = FakePhoneEngine(keeper: keeper);
            engines.add(engine);
            return engine;
          },
    );
    await account.start();
    await waitUntil(
      () => engines.isNotEmpty && engines.single.resumeCalls > 0,
      reason: 'pull again after restart',
    );
    expect(engines.single.started, isTrue);
    expect(account.state.stage, OnlineStage.synced);
  });

  test(
    'a stored join pulls again on the next start even before following was set',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      await _seedSignedIn(world);
      await world.store.write('aurora.online.epoch', '3');
      await world.store.write(
        'aurora.online.dataKey',
        b64url(List<int>.generate(32, (int i) => i)),
      );
      await world.store.write('aurora.online.joining', 'together');

      final List<FakePhoneEngine> engines = <FakePhoneEngine>[];
      final PhoneOnlineAccount account = world.account(
        engineFactory:
            ({
              required int epoch,
              required OnlineKeys keys,
              required String userId,
              OnlineKeeper? keeper,
              PreparedCopy? prepared,
            }) {
              final FakePhoneEngine engine = FakePhoneEngine(keeper: keeper);
              engines.add(engine);
              return engine;
            },
      );
      await account.start();
      await waitUntil(
        () => engines.isNotEmpty && engines.single.calls.contains('join:false'),
        reason: 'join repeated after restart',
      );
      expect(world.store.data['aurora.online.joining'], isNull);
    },
  );

  test('pause stops the rhythm and resume syncs again', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    await _seedSignedIn(world);
    await world.store.write('aurora.online.epoch', '3');
    await world.store.write(
      'aurora.online.dataKey',
      b64url(List<int>.generate(32, (int i) => i)),
    );
    await world.db.customStatement(
      'UPDATE sync_state SET following = 1 WHERE id = 1',
    );

    final List<FakePhoneEngine> engines = <FakePhoneEngine>[];
    final PhoneOnlineAccount account = world.account(
      engineFactory:
          ({
            required int epoch,
            required OnlineKeys keys,
            required String userId,
            OnlineKeeper? keeper,
            PreparedCopy? prepared,
          }) {
            final FakePhoneEngine engine = FakePhoneEngine(keeper: keeper);
            engines.add(engine);
            return engine;
          },
    );
    await account.start();
    await waitUntil(() => engines.isNotEmpty, reason: 'engine made');
    final FakePhoneEngine engine = engines.single;
    expect(engine.resumeCalls, greaterThanOrEqualTo(1));
    expect(engine.calls, contains('screen:true'));
    account.pause();
    expect(engine.calls, contains('screen:false'));
    final int before = engine.resumeCalls;
    await account.resume();
    expect(engine.resumeCalls, greaterThan(before));
  });
}

/// Puts a valid signed-in session and user into the store without the server.
Future<void> _seedSignedIn(PhoneWorld world) async {
  await world.store.write(
    'aurora.online.tokens',
    '{"access":"a","refresh":"r","expiresAt":9999999999999,'
        '"userId":"user-1","email":"sam@example.com"}',
  );
  await world.store.write('aurora.online.userId', 'user-1');
  await world.store.write('aurora.online.email', 'sam@example.com');
}
