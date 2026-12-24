// Faults found when the corrected engine was read again: changes that could
// be lost, defaults that came back, and moves cut off half way.
import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/core/keeping.dart';
import 'package:aurora/online/core/sync.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';
import 'sync_helpers.dart';

final class _Keeper implements OnlineKeeper {
  PreparedCopy? prepared;
  int? live;

  @override
  Future<void> copyPrepared(PreparedCopy copy) async => prepared = copy;

  @override
  Future<void> copyLive(int epoch, List<int> dataKey) async {
    live = epoch;
    prepared = null;
  }
}

final class _Cache implements OnlineCache {
  final Map<String, OnlinePullRow> rows = <String, OnlinePullRow>{};
  int cursor = 0;

  @override
  Future<void> pulled(int epoch, List<OnlinePullRow> rows, int cursor) async {
    for (final row in rows) {
      this.rows[row.k] = row;
    }
    this.cursor = cursor;
  }

  @override
  Future<void> waiting(int epoch, List<OnlinePushedRow> rows) async {}
}

Future<TestDevice> _signedIn(
  FakeServer server, {
  OnlineSyncTiming timing = const OnlineSyncTiming(),
}) async {
  final device = TestDevice(
    server,
    name: 'Phone A',
    email: 'sam@example.com',
    password: 'correct horse',
    passphrase: 'a long passphrase',
    timing: timing,
  );
  await device.api.signUp(
    device.email,
    device.password,
    redirectTo: 'https://aurora.test',
  );
  server.confirm(device.email);
  await device.signIn();
  return device;
}

void main() {
  late FakeServer server;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  setUp(() => server = FakeServer());

  test('a change taken back here does not hide a change from there', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'Start');
    await a.syncNow();
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    final int base = (await markOf(a.db, 'tasks', ['t1']))!.stamp;
    a.offline = true;
    await setTaskTitle(a.db, 't1', 'Other');
    await setTaskTitle(a.db, 't1', 'Start');
    await setMarkStamp(a.db, 'tasks', ['t1'], base + 100);
    a.offline = false;
    await a.syncNow();

    await setTaskTitle(b.db, 't1', 'From B');
    await setMarkStamp(b.db, 'tasks', ['t1'], base + 50);
    await b.syncNow();
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(a.db, 't1'), await taskTitle(b.db, 't1'));
    expect(await taskTitle(a.db, 't1'), 'From B');
  });

  test('an older version from the server is refused', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'First');
    await a.syncNow();
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);
    final user = server.usersById.keys.single;
    final epoch = server.liveEpoch(user)!;
    final items = server.items['$user/${epoch.epoch}']!;
    final before = <String, (int, String)>{
      for (final item in items.values) item.k: (item.stamp, item.body),
    };
    server.advance(const Duration(minutes: 1));
    await setTaskTitle(a.db, 't1', 'Second');
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'Second');

    // The server hands out what it had before, as if it were news.
    for (final item in items.values) {
      final (int, String)? was = before[item.k];
      if (was == null) continue;
      item.stamp = was.$1;
      item.body = was.$2;
      item.seq = ++epoch.head;
    }
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(a.db, 't1'), 'Second');
    expect(await taskTitle(b.db, 't1'), 'Second');
    expect((await markOf(b.db, 'tasks', <Object?>['t1']))!.seen, isPositive);

    // A real change still comes through.
    server.advance(const Duration(minutes: 1));
    await setTaskTitle(a.db, 't1', 'Third');
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'Third');
  });

  for (final bool changedHere in <bool>[false, true]) {
    test('reading again learns the newest version of every row '
        '(changed here: $changedHere)', () async {
      final a = await newAccount(server);
      addTearDown(a.close);
      await addTask(a.db, 't1', 'First');
      await a.syncNow();
      final user = server.usersById.keys.single;
      final epoch = server.liveEpoch(user)!;
      final items = server.items['$user/${epoch.epoch}']!;
      final before = <String, (int, String)>{
        for (final item in items.values) item.k: (item.stamp, item.body),
      };
      server.advance(const Duration(minutes: 1));
      await setTaskTitle(a.db, 't1', 'Second');
      await a.syncNow();

      // As right after the update: nothing known yet, reading from the start.
      await a.db.customStatement('UPDATE sync_marks SET seen = 0');
      await a.db.customStatement(
        "UPDATE settings SET value = '${epoch.epoch}:0' "
        "WHERE key = 'online.cursor'",
      );
      if (changedHere) {
        server.advance(const Duration(minutes: 1));
        await setTaskTitle(a.db, 't1', 'Third');
      }
      await a.syncNow();
      expect(await taskTitle(a.db, 't1'), changedHere ? 'Third' : 'Second');
      final marks = await a.db.select(a.db.syncMarks).get();
      expect(marks.where((m) => m.seen < m.stamp), isEmpty);

      for (final item in items.values) {
        final (int, String)? was = before[item.k];
        if (was == null) continue;
        item.stamp = was.$1;
        item.body = was.$2;
        item.seq = ++epoch.head;
      }
      await a.syncNow();
      expect(await taskTitle(a.db, 't1'), changedHere ? 'Third' : 'Second');
    });
  }

  test('joining again with replace brings everything back', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'Online');
    await a.syncNow();
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);
    await b.sync!.join(replace: true);
    expect(await taskTitle(b.db, 't1'), 'Online');
    await b.sync!.join(replace: true);
    expect(await taskTitle(b.db, 't1'), 'Online');
    expect(await allRows(b.db), await allRows(a.db));
  });

  test('defaults stay behind when joining is tried again', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await a.db.customStatement(
      "UPDATE settings SET value = '3000' WHERE key = 'kcalGoal'",
    );
    await a.syncNow();
    final online = await a.db
        .customSelect("SELECT value FROM settings WHERE key = 'kcalGoal'")
        .getSingle();
    expect(online.read<String>('value'), '3000');

    final b = TestDevice(
      server,
      name: 'Phone B',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
    );
    addTearDown(b.close);
    await b.signIn();
    expect(await b.unlock(a.passphrase), isTrue);
    b.attach();
    b.offline = true;
    await b.sync!.join(replace: false);
    expect(b.sync!.state.stage, OnlineStage.waiting);
    b.offline = false;
    await b.sync!.join(replace: false);
    await a.syncNow();
    for (final device in [a, b]) {
      final row = await device.db
          .customSelect("SELECT value FROM settings WHERE key = 'kcalGoal'")
          .getSingle();
      expect(row.read<String>('value'), '3000');
    }
  });

  test(
    'joining another copy offers what was online elsewhere before',
    () async {
      final a = await newAccount(server);
      addTearDown(a.close);
      await addTask(a.db, 'old', 'From the first copy');
      await a.syncNow();

      final b = TestDevice(
        server,
        name: 'Phone B',
        email: a.email,
        password: a.password,
        passphrase: 'another passphrase',
      );
      addTearDown(b.close);
      await b.signIn();
      await b.startCopy();

      expect(await a.unlock('another passphrase'), isTrue);
      a.sync!.dispose();
      a.attach();
      await a.sync!.join(replace: false);
      await b.syncNow();
      expect(await taskTitle(b.db, 'old'), 'From the first copy');
    },
  );

  test('a first upload without internet goes on later by itself', () async {
    final a = await _signedIn(
      server,
      timing: const OnlineSyncTiming(
        changeDelay: Duration(milliseconds: 20),
        retryDelays: <Duration>[Duration(milliseconds: 30)],
      ),
    );
    addTearDown(a.close);
    final keeper = _Keeper();
    a.keeper = keeper;
    await addTask(a.db, 't1', 'Mine');
    a.offline = true;
    await expectLater(a.startCopy(), throwsA(isA<OnlineException>()));
    expect(keeper.prepared, isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(a.sync!.state.stage, OnlineStage.waiting);

    a.offline = false;
    final watch = Stopwatch()..start();
    while (a.sync!.state.stage != OnlineStage.synced) {
      if (watch.elapsed.inSeconds > 8) fail('never went online');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(keeper.live, a.sync!.epoch);
    final b = TestDevice(
      server,
      name: 'Phone B',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
    );
    addTearDown(b.close);
    await b.signIn();
    await b.join(a.passphrase);
    expect(await taskTitle(b.db, 't1'), 'Mine');
  });

  test('rows of a copy that is not live leave the marks alone', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'One');
    await a.syncNow();
    var changed = false;
    // The first progress above zero comes after rows went to the new copy.
    await expectLater(
      a.sync!.changePassphrase(
        'a second passphrase',
        onProgress: (double value) {
          if (value > 0 && !changed) {
            changed = true;
            a.offline = true;
          }
        },
      ),
      throwsA(isA<OnlineException>()),
    );
    expect(changed, isTrue);
    await addTask(a.db, 't2', 'Two');
    final mark = await markOf(a.db, 'tasks', ['t2']);
    expect(mark!.dirty, isTrue);
    expect(mark.sent, isNull);
  });

  test('a browser does not bring removed built-in rows back', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final categories = await a.db.select(a.db.categories).get();
    await (a.db.delete(
      a.db.categories,
    )..where((c) => c.id.equals(categories.first.id))).go();
    // Removed before Aurora went online: nothing online speaks about it.
    await a.db.customStatement(
      "DELETE FROM sync_marks WHERE tbl = 'categories' AND dirty = 1",
    );
    await a.sync!.uploadFirstCopy('a long passphrase', onProgress: (_) {});
    await a.syncNow();

    final cache = _Cache();
    final b = TestDevice(
      server,
      name: 'Laptop',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
      browser: true,
    )..cache = cache;
    addTearDown(b.close);
    await b.signIn();
    await b.unlock(a.passphrase);
    b.attach();
    await b.sync!.join(replace: true);
    expect(await allRows(b.db), await allRows(a.db));

    final c = TestDevice(
      server,
      name: 'Laptop',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
      browser: true,
    );
    addTearDown(c.close);
    await c.signIn();
    await c.unlock(a.passphrase);
    c.attach();
    c.offline = true;
    await c.sync!.restore(
      rows: cache.rows.values.toList(),
      cursor: cache.cursor,
      waiting: const <OnlinePushedRow>[],
    );
    expect(await allRows(c.db), await allRows(a.db));
    await expectForeignKeysIntact(c.db);
  });
}
