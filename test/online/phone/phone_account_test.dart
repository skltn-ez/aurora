import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:drift/drift.dart' show QueryRow, Variable;
import 'package:flutter_test/flutter_test.dart';

import '../core/fake_server.dart';
import 'phone_helpers.dart';

Future<void> _login(
  PhoneWorld world,
  PhoneOnlineAccount account, {
  String email = 'sam@example.com',
  String password = 'correct horse',
}) async {
  await account.createLogin(email, password);
  world.server.confirm(email);
  await account.signIn(email, password);
}

Future<void> _on(
  PhoneWorld world,
  PhoneOnlineAccount account, {
  String email = 'sam@example.com',
  String password = 'correct horse',
  String passphrase = 'a long passphrase',
}) async {
  await _login(world, account, email: email, password: password);
  await account.startNewCopy(passphrase);
  await waitUntil(
    () => account.state.stage == OnlineStage.synced,
    reason: 'first upload',
  );
}

void main() {
  test(
    'watch gives the current state first and always has email and copyKept',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount account = world.account();
      await account.start();
      final List<OnlineState> seen = <OnlineState>[];
      final StreamSubscription<OnlineState> sub = account.watch().listen(
        seen.add,
      );
      addTearDown(sub.cancel);
      await waitUntil(() => seen.isNotEmpty, reason: 'current state');
      expect(seen.first.stage, OnlineStage.off);
      expect(seen.first.email, isNull);
      expect(seen.first.copyKept, isFalse);
      await _on(world, account);
      await waitUntil(
        () => seen.any((OnlineState s) => s.stage == OnlineStage.synced),
        reason: 'next state on the same stream',
      );
      final OnlineState on = seen.last;
      expect(on.email, 'sam@example.com');
      expect(on.copyKept, isFalse);
    },
  );

  test(
    'the whole sheet path: login, link again, sign in, first upload',
    () async {
      final PhoneWorld world = PhoneWorld(now: DateTime.utc(2026, 12, 24, 9));
      addTearDown(world.close);
      final PhoneOnlineAccount account = world.account();
      await account.start();
      expect(account.address, 'aurora.example.test');

      await account.createLogin('sam@example.com', 'correct horse');
      await account.sendLinkAgain();
      world.server.confirm('sam@example.com');
      expect(await account.signIn(), OnlineFound.nothing);
      expect(account.state.email, 'sam@example.com');

      await addTask(world.clock, world.db, 'task-1', 'Call the bank');
      await account.startNewCopy('a long passphrase');
      expect(account.state.stage, OnlineStage.moving);
      expect(account.state.move, OnlineMove.firstUpload);
      await waitUntil(
        () => account.state.stage == OnlineStage.synced,
        reason: 'first upload',
      );
      expect(account.state.email, 'sam@example.com');
      expect(account.state.copyKept, isFalse);
      final String userId = world.server.usersByEmail['sam@example.com']!.id;
      final int epoch = world.server.liveEpoch(userId)!.epoch;
      expect(world.server.itemsOf(userId, epoch), isNotEmpty);
    },
  );

  test(
    'turning off keeps the copy and unlocking turns straight back on',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount account = world.account();
      await _on(world, account);

      await account.turnOff(deleteCopy: false);
      expect(account.state.stage, OnlineStage.off);
      expect(account.state.copyKept, isTrue);
      expect(account.state.email, 'sam@example.com');
      expect(
        world.store.data.keys,
        contains('aurora.online.tokens'),
        reason: 'the login is kept so the copy can still be deleted',
      );
      expect(world.store.data['aurora.online.epoch'], isNotEmpty);
      expect(world.store.data['aurora.online.dataKey'], isNotEmpty);

      expect(
        await account.signIn('sam@example.com', 'correct horse'),
        OnlineFound.copy,
      );
      expect(await account.unlock('a long passphrase'), isTrue);
      await waitUntil(
        () => account.state.stage == OnlineStage.synced,
        reason: 'back on',
      );
      expect(account.state.copyKept, isFalse);
    },
  );

  test('deleting the online copy clears the kept keys and email', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);

    await account.turnOff(deleteCopy: true);
    expect(account.state.stage, OnlineStage.off);
    expect(account.state.copyKept, isFalse);
    expect(account.state.email, isNull);
    expect(world.store.data['aurora.online.epoch'], isNull);
    expect(world.store.data['aurora.online.dataKey'], isNull);
    expect(world.store.data['aurora.online.tokens'], isNull);

    // A fresh sign in finds no copy any more.
    world.server.confirm('sam@example.com');
    expect(
      await account.signIn('sam@example.com', 'correct horse'),
      OnlineFound.nothing,
    );
  });

  test('login details stay in memory only for their short life', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account(
      credentialLifetime: const Duration(milliseconds: 30),
    );
    await account.start();
    await account.createLogin('sam@example.com', 'correct horse');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await expectLater(account.signIn(), throwsA(isA<OnlineException>()));
    await expectLater(account.sendLinkAgain(), throwsA(isA<OnlineException>()));
  });

  test('a wrong passphrase changes nothing', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    final String? epochBefore = world.store.data['aurora.online.epoch'];
    final String? keyBefore = world.store.data['aurora.online.dataKey'];
    await expectLater(
      account.unlock('the wrong passphrase'),
      throwsA(
        isA<OnlineException>().having(
          (OnlineException e) => e.problem,
          'problem',
          OnlineProblem.wrongPassphrase,
        ),
      ),
    );
    expect(world.store.data['aurora.online.epoch'], epochBefore);
    expect(world.store.data['aurora.online.dataKey'], keyBefore);
    expect(account.state.stage, OnlineStage.synced);
  });

  test(
    'a change of passphrase needs internet and signs out other devices',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount first = world.account();
      await _on(world, first);

      final AuroraDatabase otherDb = AuroraDatabase.memory();
      addTearDown(otherDb.close);
      final MemoryOnlineStore otherStore = MemoryOnlineStore();
      final PhoneOnlineAccount other = world.accountOn(
        db: otherDb,
        store: otherStore,
        deviceName: 'Phone B',
      );
      await other.start();
      await other.signIn('sam@example.com', 'correct horse');
      expect(await other.unlock('a long passphrase'), isFalse);
      await other.join(replace: false);
      await waitUntil(
        () => other.state.stage == OnlineStage.synced,
        reason: 'second device join',
      );

      world.server.offline = true;
      await expectLater(
        first.changePassphrase('another long passphrase'),
        throwsA(
          isA<OnlineException>().having(
            (OnlineException e) => e.problem,
            'problem',
            OnlineProblem.offline,
          ),
        ),
      );
      expect(first.state.stage, isNot(OnlineStage.moving));
      world.server.offline = false;

      await first.changePassphrase('another long passphrase');
      await waitUntil(
        () => first.state.stage == OnlineStage.synced,
        reason: 'new passphrase',
      );
      // Every other device is signed out, so its next sync says so.
      await other.syncNow();
      await waitUntil(
        () => other.state.stage == OnlineStage.signedOut,
        reason: 'other device signed out',
      );
      expect(other.state.email, 'sam@example.com');
      expect(
        await first.unlock('another long passphrase'),
        isTrue,
        reason: 'the first phone keeps its new copy',
      );
    },
  );

  test('a removed device stops syncing, keeps data and following, and can sign back in', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    await addTask(world.clock, world.db, 'task-1', 'Still here');
    await account.syncNow();
    final String userId = world.server.usersByEmail['sam@example.com']!.id;
    final String sessionId = world.server.sessions.values
        .firstWhere((FakeSession s) => s.userId == userId)
        .id;
    world.server.removeSession(sessionId);

    await account.syncNow();
    await waitUntil(
      () => account.state.stage == OnlineStage.signedOut,
      reason: 'signed out after removal',
    );
    expect(account.state.email, 'sam@example.com');
    expect(world.store.data['aurora.online.tokens'], isNull);
    // The data and the marks that follow it stay.
    final List<QueryRow> rows = await world.db
        .customSelect("SELECT title FROM tasks WHERE id = 'task-1'")
        .get();
    expect(rows.length, 1);
    final List<QueryRow> stateRows = await world.db
        .customSelect('SELECT following FROM sync_state WHERE id = 1')
        .get();
    expect(stateRows.first.read<int>('following'), 1);

    // Signing back in with the same passphrase turns it on again.
    world.server.confirm('sam@example.com');
    expect(
      await account.signIn('sam@example.com', 'correct horse'),
      OnlineFound.copy,
    );
    expect(account.copySynced, isNotNull);
    expect(await account.unlock('a long passphrase'), isTrue);
    await waitUntil(
      () => account.state.stage == OnlineStage.synced,
      reason: 'signed back in',
    );
  });

  test(
    'an epoch changed elsewhere signs out here and joins the new copy',
    () async {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount first = world.account();
      await _on(world, first);
      await addTask(world.clock, world.db, 'task-1', 'From the first phone');
      await first.syncNow();

      final AuroraDatabase otherDb = AuroraDatabase.memory();
      addTearDown(otherDb.close);
      final MemoryOnlineStore otherStore = MemoryOnlineStore();
      final PhoneOnlineAccount other = world.accountOn(
        db: otherDb,
        store: otherStore,
        deviceName: 'Phone B',
      );
      await other.start();
      await other.signIn('sam@example.com', 'correct horse');
      expect(await other.unlock('a long passphrase'), isFalse);
      await other.join(replace: false);
      await waitUntil(
        () => other.state.stage == OnlineStage.synced,
        reason: 'join',
      );
      await other.changePassphrase('a newer long passphrase');
      await waitUntil(
        () => other.state.stage == OnlineStage.synced,
        reason: 'new passphrase',
      );

      await first.syncNow();
      await waitUntil(
        () => first.state.stage == OnlineStage.signedOut,
        reason: 'epoch changed',
      );
      expect(first.state.email, 'sam@example.com');
      world.server.confirm('sam@example.com');
      expect(
        await first.signIn('sam@example.com', 'correct horse'),
        OnlineFound.copy,
      );
      expect(await first.unlock('a newer long passphrase'), isFalse);
      await first.join(replace: false);
      await waitUntil(
        () => first.state.stage == OnlineStage.synced,
        reason: 'joined new copy',
      );
    },
  );

  test('join keeps what is here or replaces it', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount first = world.account();
    await _on(world, first);
    await addTask(world.clock, world.db, 'from-first', 'From first');
    await first.syncNow();

    // A second phone joins together: its own task is kept and uploaded.
    final AuroraDatabase togetherDb = AuroraDatabase.memory();
    addTearDown(togetherDb.close);
    final MemoryOnlineStore togetherStore = MemoryOnlineStore();
    final PhoneOnlineAccount together = world.accountOn(
      db: togetherDb,
      store: togetherStore,
      deviceName: 'Together',
    );
    await together.start();
    await addTask(world.clock, togetherDb, 'local-only', 'Local only');
    await together.signIn('sam@example.com', 'correct horse');
    expect(await together.unlock('a long passphrase'), isFalse);
    await together.join(replace: false);
    await waitUntil(
      () => together.state.stage == OnlineStage.synced,
      reason: 'join together',
    );
    await first.syncNow();
    await waitUntil(
      () async =>
          (await world.db
                  .customSelect("SELECT 1 FROM tasks WHERE id = 'local-only'")
                  .get())
              .isNotEmpty,
      reason: 'local task uploaded',
    );

    // A third phone replaces: its own task is gone, the online ones stay.
    final AuroraDatabase replaceDb = AuroraDatabase.memory();
    addTearDown(replaceDb.close);
    final MemoryOnlineStore replaceStore = MemoryOnlineStore();
    final PhoneOnlineAccount replacing = world.accountOn(
      db: replaceDb,
      store: replaceStore,
      deviceName: 'Replace',
    );
    await replacing.start();
    await addTask(world.clock, replaceDb, 'about-to-go', 'About to go');
    await replacing.signIn('sam@example.com', 'correct horse');
    expect(await replacing.unlock('a long passphrase'), isFalse);
    await replacing.join(replace: true);
    await waitUntil(
      () => replacing.state.stage == OnlineStage.synced,
      reason: 'join replace',
    );
    final List<QueryRow> gone = await replaceDb
        .customSelect("SELECT 1 FROM tasks WHERE id = 'about-to-go'")
        .get();
    expect(gone, isEmpty);
    expect(await _hasTask(replaceDb, 'from-first'), isTrue);
  });

  test('offline keeps changes waiting and never loses them', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    world.server.offline = true;
    await addTask(world.clock, world.db, 'offline-task', 'Offline task');
    await account.syncNow();
    await waitUntil(
      () => account.state.stage == OnlineStage.waiting,
      reason: 'waiting offline',
    );
    await waitUntil(() => account.state.waiting > 0, reason: 'waiting count');
    world.server.offline = false;
    await account.syncNow();
    await waitUntil(
      () => account.state.stage == OnlineStage.synced,
      reason: 'back online',
    );
    expect(account.state.waiting, 0);
  });

  test('no internet: deleting stays on, turning off keeps the copy', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    world.server.offline = true;
    await expectLater(
      account.turnOff(deleteCopy: true),
      throwsA(
        isA<OnlineException>().having(
          (OnlineException e) => e.problem,
          'problem',
          OnlineProblem.offline,
        ),
      ),
    );
    expect(account.state.stage, OnlineStage.synced);
    expect(world.store.data['aurora.online.epoch'], isNotNull);

    await account.turnOff(deleteCopy: false);
    expect(account.state.stage, OnlineStage.off);
    expect(account.state.copyKept, isTrue);
  });

  test('unreadable secure storage is signed out, not a crash', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account(
      storage: UnreadableOnlineStore(),
    );
    await account.start();
    expect(account.state.stage, OnlineStage.signedOut);
    expect(account.state.copyKept, isFalse);
    // The account can still be disposed cleanly.
    await account.dispose();
  });

  test('a sign-out that failed is shown and done later', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    final PhoneOnlineAccount other = await _second(world);

    world.server.offline = true;
    await account.turnOff(deleteCopy: false);
    expect(account.state.stage, OnlineStage.off);
    expect(account.state.signOut, OnlineSignOut.waiting);
    await account.retrySignOut();
    expect(account.state.signOut, OnlineSignOut.waiting);
    await account.dispose();

    // It is still known after Aurora was closed, and done by itself.
    world.server.offline = false;
    final PhoneOnlineAccount again = world.account();
    await again.start();
    await waitUntil(
      () => again.state.signOut == OnlineSignOut.none,
      reason: 'signed out later',
    );
    expect(world.store.data.containsKey(kOnlineSignOutKey), isFalse);
    await other.syncNow();
    await waitUntil(
      () => other.state.stage == OnlineStage.signedOut,
      reason: 'the other one is out',
    );
  });

  test('a sign-out that needs a login first says so', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount account = world.account();
    await _on(world, account);
    await _second(world);
    world.server.offline = true;
    await account.turnOff(deleteCopy: false);
    await account.dispose();
    world.server.offline = false;
    world.store.data.remove(kOnlineTokensKey);

    final PhoneOnlineAccount again = world.account();
    await again.start();
    await waitUntil(
      () => again.state.signOut == OnlineSignOut.needsLogin,
      reason: 'needs a login',
    );
    await again.signIn('sam@example.com', 'correct horse');
    await again.unlock('a long passphrase');
    await waitUntil(
      () => again.state.signOut == OnlineSignOut.none,
      reason: 'done after signing in',
    );
  });

  test('forget removes every key, also signed out and offline', () async {
    for (final bool signedOut in <bool>[true, false]) {
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount account = world.account();
      await _on(world, account);
      await addTask(world.clock, world.db, 't1', 'Private');
      await account.syncNow();
      if (signedOut) {
        world.server.sessions.values.single.removed = true;
        await account.syncNow();
        await waitUntil(
          () => account.state.stage == OnlineStage.signedOut,
          reason: 'signed out',
        );
      }
      world.server.offline = true;
      await account.forget();
      expect(world.store.data, isEmpty);
      expect(account.state.stage, OnlineStage.off);
      expect(account.state.email, isNull);
      expect(account.state.copyKept, isFalse);
      expect(account.state.signOut, OnlineSignOut.none);
      await world.db.deleteEverything();
      expect(await world.db.select(world.db.syncMarks).get(), isEmpty);
      expect(
        (await world.db.select(world.db.syncState).getSingle()).following,
        isFalse,
      );
      // The online copy itself is untouched.
      expect(world.server.items.values.single, isNotEmpty);
    }
  });

  test('devices are listed and one can be signed out', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount first = world.account(deviceName: 'Phone A');
    await _on(world, first);
    final AuroraDatabase otherDb = AuroraDatabase.memory();
    addTearDown(otherDb.close);
    final MemoryOnlineStore otherStore = MemoryOnlineStore();
    final PhoneOnlineAccount other = world.accountOn(
      db: otherDb,
      store: otherStore,
      deviceName: 'Phone B',
    );
    await other.start();
    await other.signIn('sam@example.com', 'correct horse');
    expect(await other.unlock('a long passphrase'), isFalse);
    await other.join(replace: false);
    await waitUntil(
      () => other.state.stage == OnlineStage.synced,
      reason: 'join',
    );
    final List<OnlineDevice> devices = await first.devices();
    expect(
      devices.map((OnlineDevice d) => d.name),
      containsAll(<String>['Phone A', 'Phone B']),
    );
    final OnlineDevice otherDevice = devices.firstWhere(
      (OnlineDevice d) => d.name == 'Phone B',
    );
    await first.signOutDevice(otherDevice.id);
    await other.syncNow();
    await waitUntil(
      () => other.state.stage == OnlineStage.signedOut,
      reason: 'signed out from the list',
    );
  });
}

/// A second device that is signed in and in sync, such as a browser.
Future<PhoneOnlineAccount> _second(PhoneWorld world) async {
  final AuroraDatabase db = AuroraDatabase.memory();
  addTearDown(db.close);
  final PhoneOnlineAccount other = world.accountOn(
    db: db,
    store: MemoryOnlineStore(),
    deviceName: 'Phone B',
  );
  await other.start();
  await other.signIn('sam@example.com', 'correct horse');
  await other.unlock('a long passphrase');
  await other.join(replace: false);
  await waitUntil(
    () => other.state.stage == OnlineStage.synced,
    reason: 'join',
  );
  return other;
}

Future<bool> _hasTask(AuroraDatabase db, String id) async {
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT 1 FROM tasks WHERE id = ?',
        variables: <Variable<Object>>[Variable<String>(id)],
      )
      .get();
  return rows.isNotEmpty;
}
