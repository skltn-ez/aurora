// Two and three devices on memory databases, one fake server that behaves
// like schema.sql.
import 'dart:math';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/core/rows.dart';
import 'package:aurora/online/core/sync.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';
import 'sync_helpers.dart';

Future<void> _putSetting(AuroraDatabase db, String key, String value) async {
  await db.customStatement(
    "INSERT INTO settings (key, type, value) VALUES (?, 'string', ?) "
    'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
    <Object?>[key, value],
  );
}

Future<String?> _getSetting(AuroraDatabase db, String key) async {
  final rows = await db
      .customSelect(
        'SELECT value FROM settings WHERE key = ?',
        variables: [Variable<String>(key)],
      )
      .get();
  return rows.isEmpty ? null : rows.first.read<String>('value');
}

Future<List<String>> _taskIds(AuroraDatabase db) async {
  final rows = await db.customSelect('SELECT id FROM tasks ORDER BY id').get();
  return [for (final row in rows) row.read<String>('id')];
}

Future<void> _syncAll(Iterable<TestDevice> devices) async {
  for (final device in devices) {
    await device.syncNow();
  }
}

Future<void> _waitFor(
  bool Function() done, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > timeout) {
      fail('timed out waiting for the sync');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late FakeServer server;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    server = FakeServer(now: () => DateTime.utc(2026, 12, 24, 9));
  });

  test('a task travels both ways between two devices', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'On the phone');
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'On the phone');

    await addTask(b.db, 't2', 'On the browser');
    await b.syncNow();
    await a.syncNow();
    expect(await taskTitle(a.db, 't2'), 'On the browser');
  });

  test('every table travels both ways', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    final sampleA = SampleRows(a.db, await SyncSchema.load(a.db));
    await sampleA.insertAll(n: 1);
    await _putSetting(a.db, 'theme', 'dark');
    await _putSetting(a.db, 'timeZone', 'Asia/Kolkata');
    await a.syncNow();
    await b.syncNow();

    expect(await allRows(b.db), await allRows(a.db));
    expect(await _getSetting(b.db, 'theme'), 'dark');
    // A device-only setting never goes online.
    expect(await _getSetting(b.db, 'timeZone'), isNot('Asia/Kolkata'));

    final sampleB = SampleRows(b.db, await SyncSchema.load(b.db));
    await sampleB.insertAll(n: 2);
    await _putSetting(b.db, 'theme', 'light');
    await b.syncNow();
    await a.syncNow();

    expect(await allRows(a.db), await allRows(b.db));
    expect(await _getSetting(a.db, 'theme'), 'light');
    for (final row in (await allRows(
      a.db,
      includeDeviceSettings: true,
    ))['tasks']!) {
      expect(row['id'], isNotNull);
    }
  });

  test('the latest change wins in both orders', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'first');
    await setMarkStamp(a.db, 'tasks', ['t1'], server.nowMs + 1001);
    await a.syncNow();
    await b.syncNow();

    // B wins when B is later...
    await setTaskTitle(b.db, 't1', 'from B');
    await setMarkStamp(b.db, 'tasks', ['t1'], server.nowMs + 1002);
    await b.syncNow();
    await a.syncNow();
    expect(await taskTitle(a.db, 't1'), 'from B');
    expect(await taskTitle(b.db, 't1'), 'from B');

    // ... and A wins when A is later, whichever order the devices sync in.
    await setTaskTitle(b.db, 't1', 'B again');
    await setMarkStamp(b.db, 'tasks', ['t1'], server.nowMs + 1003);
    await b.syncNow();
    await setTaskTitle(a.db, 't1', 'A later');
    await setMarkStamp(a.db, 'tasks', ['t1'], server.nowMs + 1004);
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(a.db, 't1'), 'A later');
    expect(await taskTitle(b.db, 't1'), 'A later');
  });

  test('delete against edit, both ways', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'alive');
    await setMarkStamp(a.db, 'tasks', ['t1'], server.nowMs + 1101);
    await a.syncNow();
    await b.syncNow();

    // A deletes, B edits later: the row comes back with B's text.
    await deleteTask(a.db, 't1');
    await setMarkStamp(a.db, 'tasks', ['t1'], server.nowMs + 1102);
    await a.syncNow();
    await setTaskTitle(b.db, 't1', 'edited');
    await setMarkStamp(b.db, 'tasks', ['t1'], server.nowMs + 1103);
    await b.syncNow();
    await a.syncNow();
    expect(await taskTitle(a.db, 't1'), 'edited');
    expect(await taskTitle(b.db, 't1'), 'edited');

    // B edits, A deletes later: the row stays gone.
    await setTaskTitle(b.db, 't1', 'edited again');
    await setMarkStamp(b.db, 'tasks', ['t1'], server.nowMs + 1104);
    await b.syncNow();
    await deleteTask(a.db, 't1');
    await setMarkStamp(a.db, 'tasks', ['t1'], server.nowMs + 1105);
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(a.db, 't1'), isNull);
    expect(await taskTitle(b.db, 't1'), isNull);
  });

  test('a parent deleted here while a child is added there', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 'p1', 'Parent');
    await setMarkStamp(a.db, 'tasks', ['p1'], server.nowMs + 1201);
    await a.syncNow();
    await b.syncNow();

    await deleteTask(a.db, 'p1');
    await setMarkStamp(a.db, 'tasks', ['p1'], server.nowMs + 1202);
    await a.syncNow();

    await b.db.customInsert(
      'INSERT INTO task_completions (task_id, day, done) VALUES (?, ?, 1)',
      variables: [Variable<String>('p1'), Variable<String>('2026-12-24')],
      updates: {b.db.taskCompletions},
    );
    await setMarkStamp(b.db, 'task_completions', [
      'p1',
      '2026-12-24',
    ], server.nowMs + 1203);
    await b.syncNow();

    await a.syncNow();
    await b.syncNow();
    await a.syncNow();

    expect(await taskTitle(a.db, 'p1'), isNull);
    expect(await a.db.select(a.db.taskCompletions).get(), isEmpty);
    expect(await b.db.select(b.db.taskCompletions).get(), isEmpty);
    await expectForeignKeysIntact(a.db);
    await expectForeignKeysIntact(b.db);
  });

  test('a category deleted here while a transaction uses it there', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await a.db
        .into(a.db.categories)
        .insert(
          CategoriesCompanion.insert(id: 'c1', name: 'Food', kind: 'expense'),
        );
    await setMarkStamp(a.db, 'categories', ['c1'], server.nowMs + 1301);
    await a.syncNow();
    await b.syncNow();

    await (a.db.delete(a.db.categories)..where((c) => c.id.equals('c1'))).go();
    await setMarkStamp(a.db, 'categories', ['c1'], server.nowMs + 1302);
    await a.syncNow();

    await b.db
        .into(b.db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: 'x1',
            day: '2026-12-24',
            kind: 'expense',
            amountMinor: 100,
            categoryId: const Value<String>('c1'),
            createdAtUtc: '2026-12-24T00:00:00Z',
          ),
        );
    await setMarkStamp(b.db, 'transactions', ['x1'], server.nowMs + 1303);
    await b.syncNow();

    await a.syncNow();
    await b.syncNow();
    await a.syncNow();

    for (final device in [a, b]) {
      final category = await (device.db.select(
        device.db.categories,
      )..where((c) => c.id.equals('c1'))).get();
      expect(category, isEmpty);
      final tx = await (device.db.select(
        device.db.transactions,
      )..where((t) => t.id.equals('x1'))).get();
      expect(tx, hasLength(1));
      expect(tx.single.categoryId, isNull);
      await expectForeignKeysIntact(device.db);
    }
  });

  test('an answer lost after the push is sent again', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'Once');
    server.losePushAnswers = 1;
    await a.syncNow();
    // The server did the work, but this device never heard so.
    expect(server.itemsOf(a.userId, a.epoch), isNotEmpty);
    expect(a.sync!.state.waiting, 1);

    await a.syncNow();
    expect(a.sync!.state.waiting, 0);
    final before = server.itemsOf(a.userId, a.epoch).length;
    await a.syncNow();
    expect(server.itemsOf(a.userId, a.epoch).length, before);
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'Once');
  });

  test('a clock 5 minutes or 2 days wrong', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    // Five minutes fast is within what the server allows.
    await addTask(a.db, 't5', 'Five minutes');
    await setMarkStamp(a.db, 'tasks', ['t5'], server.nowMs + 5 * 60 * 1000);
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't5'), 'Five minutes');

    // Two days fast is refused; the learned offset corrects the next try.
    await addTask(a.db, 't2d', 'Two days');
    await setMarkStamp(a.db, 'tasks', [
      't2d',
    ], server.nowMs + 2 * 24 * 60 * 60 * 1000);
    await expectLater(
      a.syncNow(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.clock,
        ),
      ),
    );
    // The pending change was moved to the corrected clock.
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't2d'), 'Two days');
    final mark = await markOf(a.db, 'tasks', ['t2d']);
    expect((mark!.stamp - server.nowMs).abs(), lessThan(600000));
  });

  test('a change made while its row is being sent', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'first');
    await a.syncNow();
    await b.syncNow();

    await setTaskTitle(a.db, 't1', 'sent');
    var changed = false;
    server.duringPush = () async {
      if (changed) return;
      changed = true;
      await setTaskTitle(a.db, 't1', 'changed during the send');
    };
    await a.syncNow();
    expect(changed, isTrue);
    expect(await taskTitle(a.db, 't1'), 'changed during the send');

    server.duringPush = null;
    await a.syncNow();
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'changed during the send');
    expect(a.sync!.state.waiting, 0);
  });

  test('2,000 rows upload in batches and reach a second device', () async {
    final a = TestDevice(
      server,
      name: 'Phone A',
      email: 'big@example.com',
      password: 'correct horse',
      passphrase: 'a long passphrase',
    );
    addTearDown(a.close);
    await a.api.signUp(
      'big@example.com',
      'correct horse',
      redirectTo: 'https://aurora.test',
    );
    server.confirm('big@example.com');
    await a.signIn();
    await a.db.customStatement(
      'WITH RECURSIVE n(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM n '
      'WHERE x < 2000) '
      'INSERT INTO tasks (id, title, day, reminder_lead_minutes, repeat, '
      'done, source, created_at_utc, updated_at_utc) '
      "SELECT 'bulk' || x, 'Task ' || x, '2026-12-24', 0, '', 0, 'user', "
      "'2026-12-24T00:00:00Z', '2026-12-24T00:00:00Z' FROM n",
    );
    final progress = <double>[];
    await a.startCopy(onProgress: progress.add);
    expect(progress.last, 1.0);
    expect(progress.any((value) => value > 0 && value < 1), isTrue);
    expect(server.pushCalls, greaterThanOrEqualTo(10));

    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);
    expect(await _taskIds(b.db), hasLength(2000));
    expect(await allRows(a.db), await allRows(b.db));
  });

  test('a new passphrase while another device writes', () async {
    final a = await newAccount(server, passphrase: 'the first passphrase');
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'shared');
    await a.syncNow();
    await b.syncNow();

    var wrote = false;
    server.duringPush = () async {
      if (wrote) return;
      wrote = true;
      await addTask(b.db, 'from-b', 'Written during the change');
      await b.syncNow();
    };
    await a.sync!.changePassphrase('the second passphrase', onProgress: (_) {});
    server.duringPush = null;
    expect(wrote, isTrue);

    expect(await a.unlock('the second passphrase'), isTrue);
    expect(await a.unlock('the first passphrase'), isFalse);
    expect(await b.unlock('the first passphrase'), isFalse);
    expect(await b.unlock('the second passphrase'), isTrue);
    b.attach();
    await b.sync!.enableFollowing();
    await b.syncNow();

    await a.syncNow();
    await b.syncNow();
    await a.syncNow();
    expect(await taskTitle(a.db, 'from-b'), 'Written during the change');
    expect(await taskTitle(b.db, 'from-b'), 'Written during the change');
    expect(await allRows(a.db), await allRows(b.db));
  });

  test('a new passphrase starts again after a crash', () async {
    final a = await newAccount(server, passphrase: 'the first passphrase');
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);
    await addTask(a.db, 't1', 'kept');
    await a.syncNow();
    await b.syncNow();

    // Fail while uploading the new epoch, as closing the app would.
    server.failPushes = 3;
    await expectLater(
      a.sync!.changePassphrase('the second passphrase', onProgress: (_) {}),
      throwsA(isA<OnlineException>()),
    );
    server.failPushes = 0;

    // The old copy is untouched and the old passphrase still works.
    expect(server.liveEpoch(a.userId)!.epoch, a.epoch);
    expect(await a.unlock('the second passphrase'), isFalse);
    expect(await a.unlock('the first passphrase'), isTrue);
    a.attach();
    await a.syncNow();
    expect(await taskTitle(b.db, 't1'), 'kept');

    // Next time it starts over and finishes.
    await a.sync!.changePassphrase('the second passphrase', onProgress: (_) {});
    expect(await b.unlock('the second passphrase'), isTrue);
    expect(await b.unlock('the first passphrase'), isFalse);
    b.attach();
    await b.syncNow();
    expect(await taskTitle(b.db, 't1'), 'kept');
  });

  test('turning following on marks every row once with one stamp', () async {
    final a = TestDevice(
      server,
      name: 'Phone A',
      email: 'marks@example.com',
      password: 'correct horse',
      passphrase: 'a long passphrase',
    );
    addTearDown(a.close);
    await a.api.signUp(
      'marks@example.com',
      'correct horse',
      redirectTo: 'https://aurora.test',
    );
    server.confirm('marks@example.com');
    await a.signIn();
    await addTask(a.db, 't1', 'One');
    await addTask(a.db, 't2', 'Two');

    final placeholder = await OnlineKeys.fromDataKey(List<int>.filled(32, 1));
    final sync = OnlineSync(
      db: a.db,
      api: a.api,
      clock: a.clock,
      userId: a.userId,
      epoch: 0,
      keys: placeholder,
      deviceName: a.name,
      browser: false,
      kdf: const FastKdf(),
    );
    addTearDown(sync.dispose);
    await sync.enableFollowing();

    final marks = await a.db.select(a.db.syncMarks).get();
    final dirty = marks.where((m) => m.dirty).toList();
    expect(dirty, isNotEmpty);
    expect(dirty.map((m) => m.stamp).toSet(), hasLength(1));
    expect(dirty.where((m) => m.tbl == 'tasks').map((m) => m.pk).toSet(), {
      '["t1"]',
      '["t2"]',
    });
    // A setting that belongs to this device is never marked.
    expect(
      dirty.where((m) => m.tbl == 'settings' && m.pk.contains('timeZone')),
      isEmpty,
    );
    // And the state row says following.
    expect((await a.db.select(a.db.syncState).getSingle()).following, isTrue);
  });

  test('join with replace takes the online copy', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 'online', 'From the copy');
    await a.syncNow();

    final b = TestDevice(
      server,
      name: 'Phone B',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
    );
    addTearDown(b.close);
    await b.signIn();
    await addTask(b.db, 'local', 'Only here');
    final unlocked = await OnlineSync.unlockCopy(
      api: b.api,
      userId: b.userId,
      passphrase: a.passphrase,
      kdf: const FastKdf(),
    );
    b.epoch = unlocked!.epoch;
    b.keys = unlocked.keys;
    b.attach();
    await b.sync!.join(replace: true);

    expect(await taskTitle(b.db, 'local'), isNull);
    expect(await taskTitle(b.db, 'online'), 'From the copy');
  });

  test('a change waits for the delay, and a failed try retries', () async {
    final timing = OnlineSyncTiming(
      changeDelay: const Duration(milliseconds: 60),
      period: const Duration(milliseconds: 80),
      retryDelays: const [Duration(milliseconds: 30)],
    );
    final a = await newAccount(server, timing: timing);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B', timing: timing);
    addTearDown(b.close);
    await a.sync!.start();
    // The first upload plans one more sync. Let it pass, it is not the one
    // this test times.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await a.syncNow();

    final before = server.itemsOf(a.userId, a.epoch).length;
    await addTask(a.db, 't9', 'waits');
    await Future<void>.delayed(const Duration(milliseconds: 15));
    expect(server.itemsOf(a.userId, a.epoch).length, before);

    await _waitFor(
      () =>
          server.itemsOf(a.userId, a.epoch).length > before &&
          a.sync!.state.waiting == 0,
    );
    expect(a.sync!.state.waiting, 0);

    // Offline: the try fails and is repeated after the first delay.
    a.offline = true;
    await addTask(a.db, 't10', 'retried');
    await a.syncNow();
    expect(a.sync!.state.stage, OnlineStage.waiting);
    final failed = server.itemsOf(a.userId, a.epoch).length;
    a.offline = false;
    await _waitFor(() => server.itemsOf(a.userId, a.epoch).length > failed);
    await b.syncNow();
    expect(await taskTitle(b.db, 't10'), 'retried');
  });

  test('randomised: three devices, going offline, end identical', () async {
    final rnd = Random(20261224);
    final a = await newAccount(server, email: 'rand@example.com');
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);
    final c = await joinAccount(server, a, name: 'Browser C', browser: true);
    addTearDown(c.close);
    final devices = [a, b, c];
    var ids = 0;
    var stamp = server.nowMs + 1000;

    Future<void> stampIt(
      TestDevice device,
      String table,
      List<Object?> pk,
    ) async {
      await setMarkStamp(device.db, table, pk, stamp++);
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }

    for (var step = 0; step < 120; step++) {
      final device = devices[rnd.nextInt(devices.length)];
      device.offline = rnd.nextInt(5) == 0;
      final op = rnd.nextInt(11);
      switch (op) {
        case 0:
        case 1:
          final id = 'r${ids++}';
          await addTask(device.db, id, 'Task $id');
          await stampIt(device, 'tasks', [id]);
        case 2:
          final tasks = await _taskIds(device.db);
          if (tasks.isEmpty) break;
          final id = tasks[rnd.nextInt(tasks.length)];
          await setTaskTitle(device.db, id, 'Edit $step');
          await stampIt(device, 'tasks', [id]);
        case 3:
          final tasks = await _taskIds(device.db);
          if (tasks.isEmpty) break;
          final id = tasks[rnd.nextInt(tasks.length)];
          await deleteTask(device.db, id);
          await stampIt(device, 'tasks', [id]);
        case 4:
          final tasks = await _taskIds(device.db);
          if (tasks.isEmpty) break;
          final id = tasks[rnd.nextInt(tasks.length)];
          final day =
              '2026-12-${(1 + rnd.nextInt(28)).toString().padLeft(2, '0')}';
          await device.db.customInsert(
            'INSERT OR REPLACE INTO task_completions (task_id, day, done) '
            'VALUES (?, ?, 1)',
            variables: [Variable<String>(id), Variable<String>(day)],
            updates: {device.db.taskCompletions},
          );
          await stampIt(device, 'task_completions', [id, day]);
        case 5:
          final id = 'h${ids++}';
          await device.db
              .into(device.db.habits)
              .insert(
                HabitsCompanion.insert(
                  id: id,
                  name: 'Habit $id',
                  kind: 'check',
                  createdAtUtc: '2026-12-24T00:00:00Z',
                  updatedAtUtc: '2026-12-24T00:00:00Z',
                ),
              );
          await stampIt(device, 'habits', [id]);
        case 6:
          final habits = await device.db.select(device.db.habits).get();
          if (habits.isEmpty) break;
          final habit = habits[rnd.nextInt(habits.length)];
          await device.db
              .into(device.db.habitEntries)
              .insert(
                HabitEntriesCompanion.insert(
                  habitId: habit.id,
                  day: '2026-12-24',
                  value: const Value<int>(1),
                  atUtc: '2026-12-24T08:00:00Z',
                ),
                mode: InsertMode.insertOrReplace,
              );
          await stampIt(device, 'habit_entries', [habit.id, '2026-12-24']);
        case 7:
          final id = 'm${ids++}';
          await device.db
              .into(device.db.meals)
              .insert(
                MealsCompanion.insert(
                  id: id,
                  day: '2026-12-24',
                  createdAtUtc: '2026-12-24T00:00:00Z',
                  updatedAtUtc: '2026-12-24T00:00:00Z',
                ),
              );
          await stampIt(device, 'meals', [id]);
        case 8:
          final categories = await device.db.select(device.db.categories).get();
          if (categories.isEmpty) break;
          final category = categories[rnd.nextInt(categories.length)];
          final id = 'x${ids++}';
          await device.db
              .into(device.db.transactions)
              .insert(
                TransactionsCompanion.insert(
                  id: id,
                  day: '2026-12-24',
                  kind: 'expense',
                  amountMinor: 100 + rnd.nextInt(500),
                  categoryId: Value<String?>(category.id),
                  createdAtUtc: '2026-12-24T00:00:00Z',
                ),
                mode: InsertMode.insertOrReplace,
              );
          await stampIt(device, 'transactions', [id]);
        case 9:
          final id = 'c${ids++}';
          await device.db
              .into(device.db.categories)
              .insert(
                CategoriesCompanion.insert(
                  id: id,
                  name: 'Cat $id',
                  kind: 'expense',
                ),
              );
          await stampIt(device, 'categories', [id]);
        case 10:
          await _putSetting(
            device.db,
            'theme',
            ['dark', 'light', 'auto'][rnd.nextInt(3)],
          );
          await stampIt(device, 'settings', ['theme']);
      }

      if (rnd.nextInt(2) == 0) {
        await device.syncNow();
      }
      if (step % 25 == 24) {
        for (final d in devices) {
          d.offline = false;
        }
        for (var round = 0; round < 2; round++) {
          await _syncAll(devices);
        }
      }
    }

    for (final device in devices) {
      device.offline = false;
    }
    for (var round = 0; round < 3; round++) {
      await _syncAll(devices);
    }

    final expected = await allRows(a.db);
    for (final device in devices.skip(1)) {
      expect(await allRows(device.db), expected);
    }
    for (final device in devices) {
      await expectForeignKeysIntact(device.db);
    }
    expect(expected['tasks']!.length, greaterThan(0));
  });
}
