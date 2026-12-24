// Regression tests for the faults found in the sync review: transactions,
// clock correction, moves, fingerprints, following, waiting counts, the
// browser cache and restore.
import 'dart:async';
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/core/keeping.dart';
import 'package:aurora/online/core/sync.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_server.dart';
import 'sync_helpers.dart';

Future<String?> _getSetting(AuroraDatabase db, String key) async {
  final rows = await db
      .customSelect(
        'SELECT value FROM settings WHERE key = ?',
        variables: [Variable<String>(key)],
      )
      .get();
  return rows.isEmpty ? null : rows.first.read<String>('value');
}

Future<void> _putSetting(AuroraDatabase db, String key, String value) async {
  await db.customStatement(
    "INSERT INTO settings (key, type, value) VALUES (?, 'string', ?) "
    'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
    <Object?>[key, value],
  );
}

Future<int> _stateInt(AuroraDatabase db, String column) async {
  final row = await db
      .customSelect('SELECT $column AS v FROM sync_state WHERE id = 1')
      .getSingle();
  return row.read<int>('v');
}

Future<void> _waitFor(
  FutureOr<bool> Function() done, {
  Duration timeout = const Duration(seconds: 6),
}) async {
  final watch = Stopwatch()..start();
  while (!await done()) {
    if (watch.elapsed > timeout) {
      fail('timed out waiting');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

final class RecordingKeeper implements OnlineKeeper {
  RecordingKeeper({this.isRunning});

  final bool Function()? isRunning;
  final List<PreparedCopy> prepared = <PreparedCopy>[];
  final List<int> live = <int>[];
  final List<List<int>> liveKeys = <List<int>>[];
  bool everRunningWhilePreparing = false;

  PreparedCopy? get lastPrepared => prepared.isEmpty ? null : prepared.last;

  @override
  Future<void> copyPrepared(PreparedCopy copy) async {
    if (isRunning?.call() ?? false) everRunningWhilePreparing = true;
    prepared.add(copy);
  }

  @override
  Future<void> copyLive(int epoch, List<int> dataKey) async {
    live.add(epoch);
    liveKeys.add(List<int>.of(dataKey));
  }
}

final class RecordingCache implements OnlineCache {
  final List<({int epoch, List<OnlinePullRow> rows, int cursor})> pulledCalls =
      <({int epoch, List<OnlinePullRow> rows, int cursor})>[];
  final List<({int epoch, List<OnlinePushedRow> rows})> waitingCalls =
      <({int epoch, List<OnlinePushedRow> rows})>[];

  @override
  Future<void> pulled(int epoch, List<OnlinePullRow> rows, int cursor) async {
    pulledCalls.add((
      epoch: epoch,
      rows: List<OnlinePullRow>.of(rows),
      cursor: cursor,
    ));
  }

  @override
  Future<void> waiting(int epoch, List<OnlinePushedRow> rows) async {
    waitingCalls.add((epoch: epoch, rows: List<OnlinePushedRow>.of(rows)));
  }
}

final class _CountingClient extends http.BaseClient {
  _CountingClient(this.inner);

  final http.BaseClient inner;
  int stateCalls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.path.endsWith('aurora_state')) stateCalls++;
    return inner.send(request);
  }

  @override
  void close() {}
}

final class _StatusClient extends http.BaseClient {
  _StatusClient(this.status, this.body);

  final int status;
  final String body;
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    await request.finalize().drain<void>();
    final bytes = utf8.encode(body);
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      contentLength: bytes.length,
    );
  }

  @override
  void close() {}
}

OnlineApi _apiFor(TestDevice device, http.Client client) => OnlineApi(
  baseUrl: 'https://online.example.test',
  publicKey: 'public-key',
  client: client,
  tokens: device.tokens,
  now: () => device.server.now,
  timeout: const Duration(seconds: 2),
);

Future<OnlinePushedRow> _sealWithVersion({
  required OnlineKeys keys,
  required String userId,
  required int epoch,
  required String table,
  required List<Object?> primaryKey,
  required Map<String, Object?> data,
  required int stamp,
  required int version,
}) async {
  final k = await rowName(keys: keys, table: table, primaryKey: primaryKey);
  final text = buildRowText(
    table: table,
    primaryKey: primaryKey,
    data: data,
    version: version,
  );
  final nonce = secureNonce(kOnlineNonceLength);
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode(text),
    secretKey: keys.rowsKey,
    nonce: nonce,
    aad: utf8.encode('aurora/1/row/$userId/$epoch/$k/$stamp'),
  );
  return OnlinePushedRow(k: k, stamp: stamp, body: b64url(box.concatenation()));
}

Future<TestDevice> _signedInDevice(
  FakeServer server, {
  String name = 'Phone A',
  String email = 'sam@example.com',
}) async {
  final device = TestDevice(
    server,
    name: name,
    email: email,
    password: 'correct horse',
    passphrase: 'a long passphrase',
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

  setUp(() {
    server = FakeServer(now: () => DateTime.utc(2026, 12, 24, 9));
  });

  test('an idle sync does not repair orphans nor open a transaction', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'One');
    await a.syncNow();
    await a.syncNow();

    await a.db.customStatement('PRAGMA foreign_keys = OFF');
    await a.db.customStatement(
      'INSERT INTO task_completions (task_id, day, done) VALUES (?, ?, 1)',
      <Object?>['missing-parent', '2026-12-24'],
    );
    await a.db.customStatement('PRAGMA foreign_keys = ON');

    await a.syncNow();
    expect(await a.db.select(a.db.taskCompletions).get(), hasLength(1));
  });

  test('a clock difference under five seconds is ignored', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final before = await _getSetting(a.db, 'online.clockOffset');
    server.advance(const Duration(seconds: 3));
    await a.syncNow();
    expect(await _getSetting(a.db, 'online.clockOffset'), before);
    server.advance(const Duration(seconds: 10));
    await a.syncNow();
    expect(await _getSetting(a.db, 'online.clockOffset'), isNot(before));
  });

  test('a clock error shows failing and syncNow throws', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 'clock', 'Too far ahead');
    await setMarkStamp(a.db, 'tasks', [
      'clock',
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
    expect(a.sync!.state.stage, OnlineStage.failing);
  });

  test(
    'restamp keeps clean stamps and only resets a far future last_stamp',
    () async {
      final a = await newAccount(server);
      addTearDown(a.close);
      await addTask(a.db, 'clean', 'Clean');
      await a.syncNow();
      final clean = (await markOf(a.db, 'tasks', ['clean']))!;
      expect(clean.dirty, isFalse);
      expect(await _stateInt(a.db, 'last_stamp'), greaterThan(0));

      server.advance(const Duration(seconds: 20));
      await a.syncNow();
      expect(await _stateInt(a.db, 'last_stamp'), greaterThan(0));

      await a.db.customStatement(
        'UPDATE sync_state SET last_stamp = ? WHERE id = 1',
        <Object?>[server.nowMs + 30 * 60 * 1000],
      );
      server.advance(const Duration(seconds: 20));
      await a.syncNow();
      final last = await _stateInt(a.db, 'last_stamp');
      expect(last, greaterThanOrEqualTo(clean.stamp));
      expect(last, lessThanOrEqualTo(server.nowMs + 1000));
    },
  );

  test('an unexpected error shows failing and retries', () async {
    final timing = OnlineSyncTiming(
      retryDelays: const [Duration(milliseconds: 20)],
    );
    final a = await newAccount(server, timing: timing);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B', timing: timing);
    addTearDown(b.close);

    // A row that cannot be written locally makes the pull throw something
    // that is not an online exception, after the server answered.
    final bad = await sealRow(
      keys: a.keys!,
      userId: a.userId,
      epoch: a.epoch,
      table: 'tasks',
      primaryKey: <Object?>['bad'],
      data: <String, Object?>{'id': 'bad', 'title': 'Missing fields'},
      stamp: server.nowMs + 1000,
    );
    await a.api.push(a.epoch, <OnlinePushedRow>[
      OnlinePushedRow(k: bad.k, stamp: bad.stamp, body: bad.body),
    ]);

    final counting = _CountingClient(b.client);
    final api = _apiFor(b, counting);
    b.sync?.dispose();
    final sync = OnlineSync(
      db: b.db,
      api: api,
      clock: b.clock,
      userId: b.userId,
      epoch: b.epoch,
      keys: b.keys!,
      deviceName: b.name,
      browser: false,
      kdf: const FastKdf(),
      timing: timing,
    );
    addTearDown(sync.dispose);
    await sync.start();
    await sync.syncNow();
    expect(sync.state.stage, OnlineStage.failing);
    await _waitFor(() => counting.stateCalls >= 2);
    expect(sync.state.stage, OnlineStage.failing);
  });

  test('too many tries shows failing and retries', () async {
    final timing = OnlineSyncTiming(
      retryDelays: const [Duration(milliseconds: 20)],
    );
    final a = await newAccount(server, timing: timing);
    addTearDown(a.close);
    final client = _StatusClient(429, '{"error_code":"too_many_tries"}');
    final api = _apiFor(a, client);
    final sync = OnlineSync(
      db: a.db,
      api: api,
      clock: a.clock,
      userId: a.userId,
      epoch: a.epoch,
      keys: a.keys!,
      deviceName: a.name,
      browser: false,
      kdf: const FastKdf(),
      timing: timing,
    );
    addTearDown(sync.dispose);
    await sync.start();
    await sync.syncNow();
    expect(sync.state.stage, OnlineStage.failing);
    await _waitFor(() => client.calls >= 2);
  });

  test('a newer app row shows failing for the problem', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    final future = await _sealWithVersion(
      keys: a.keys!,
      userId: a.userId,
      epoch: a.epoch,
      table: 'tasks',
      primaryKey: <Object?>['future'],
      data: <String, Object?>{
        'id': 'future',
        'title': 'From a newer Aurora',
        'day': '2026-12-24',
        'time_minutes': null,
        'time_zone': null,
        'reminder_lead_minutes': 0,
        'repeat': '',
        'group_id': null,
        'done': false,
        'source': 'user',
        'created_at_utc': '2026-12-24T00:00:00Z',
        'updated_at_utc': '2026-12-24T00:00:00Z',
      },
      stamp: server.nowMs + 1000,
      version: kOnlineSchemaVersion + 1,
    );
    await a.api.push(a.epoch, <OnlinePushedRow>[future]);

    await expectLater(b.syncNow(), throwsA(isA<OnlineException>()));
    expect(b.sync!.state.stage, OnlineStage.failing);
  });

  test(
    'a move waits for a running sync and a second move is refused',
    () async {
      final timing = OnlineSyncTiming(
        changeDelay: const Duration(milliseconds: 20),
        retryDelays: const [Duration(milliseconds: 20)],
      );
      final a = await newAccount(server, timing: timing);
      addTearDown(a.close);
      a.sync?.dispose();
      final keeper = RecordingKeeper(
        isRunning: () => a.sync?.isRunning ?? false,
      );
      a.keeper = keeper;
      a.attach();
      addTearDown(a.sync!.dispose);

      server.delay = const Duration(milliseconds: 30);
      final running = a.sync!.syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.sync!.isRunning, isTrue);

      final move = a.sync!.changePassphrase(
        'a second passphrase',
        onProgress: (_) {},
      );
      await expectLater(
        a.sync!.uploadFirstCopy('a third passphrase', onProgress: (_) {}),
        throwsA(
          isA<OnlineException>().having(
            (e) => e.problem,
            'problem',
            OnlineProblem.service,
          ),
        ),
      );
      await running;
      await move;
      server.delay = null;
      expect(keeper.everRunningWhilePreparing, isFalse);
      expect(a.sync!.state.stage, OnlineStage.synced);
    },
  );

  test('uploadFirstCopy fails after five behind answers', () async {
    final a = await _signedInDevice(server);
    addTearDown(a.close);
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
    server.commitBehind = true;
    await expectLater(
      sync.uploadFirstCopy('a long passphrase', onProgress: (_) {}),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );
  });

  test('a lost commit answer and an epoch on repeat are recognised', () async {
    var which = 0;
    for (final loseEpoch in <bool>[false, true]) {
      final a = await _signedInDevice(
        server,
        email: 'commit${which++}@example.com',
      );
      addTearDown(a.close);
      final placeholder = await OnlineKeys.fromDataKey(List<int>.filled(32, 1));
      final keeper = RecordingKeeper();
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
        keeper: keeper,
      );
      addTearDown(sync.dispose);
      if (loseEpoch) {
        server.failCommitEpochOnce = true;
      } else {
        server.loseCommitAnswer = true;
      }
      await sync.uploadFirstCopy('a long passphrase', onProgress: (_) {});
      expect(server.liveEpoch(a.userId)!.epoch, sync.epoch);
      expect(keeper.live, [sync.epoch]);
    }
  });

  test('pullApply takes over a live prepared copy', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final salt = List<int>.generate(16, (i) => i);
    final info = KdfInfo(rounds: kOnlineKdfDefaultRounds, salt: salt);
    final kek = await deriveKek(
      passphrase: 'the prepared passphrase',
      salt: salt,
      rounds: info.rounds,
      kdf: const FastKdf(),
    );
    final dataKey = List<int>.generate(32, (i) => 100 + i);
    final wrapped = await wrapDataKey(
      kek: kek,
      dataKey: dataKey,
      userId: a.userId,
    );
    final before = await a.api.state();
    final newEpoch = await a.api.beginEpoch(info, wrapped);
    await a.api.commitEpoch(newEpoch, before.copy!.head);

    final keeper = RecordingKeeper();
    final prepared = PreparedCopy(
      move: OnlineMove.newPassphrase,
      kdf: info,
      wrapped: wrapped,
      dataKey: dataKey,
      epoch: newEpoch,
    );
    final sync = OnlineSync(
      db: a.db,
      api: a.api,
      clock: a.clock,
      userId: a.userId,
      epoch: a.epoch,
      keys: a.keys!,
      deviceName: a.name,
      browser: false,
      kdf: const FastKdf(),
      keeper: keeper,
      prepared: prepared,
    );
    addTearDown(sync.dispose);
    await sync.pullApply();
    expect(sync.epoch, newEpoch);
    expect(keeper.live, contains(newEpoch));
  });

  test(
    'keeper is called without epoch, with epoch before commit, then live',
    () async {
      final a = await _signedInDevice(server);
      addTearDown(a.close);
      final keeper = RecordingKeeper();
      var firstHadNoEpoch = false;
      server.duringPush = () async {
        firstHadNoEpoch =
            keeper.prepared.isNotEmpty && keeper.prepared.first.epoch == null;
      };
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
        keeper: keeper,
      );
      addTearDown(sync.dispose);
      await addTask(a.db, 't1', 'Kept');
      await sync.uploadFirstCopy('a long passphrase', onProgress: (_) {});
      expect(firstHadNoEpoch, isTrue);
      expect(keeper.prepared.length, greaterThanOrEqualTo(2));
      expect(keeper.prepared.first.epoch, isNull);
      expect(keeper.prepared.last.epoch, sync.epoch);
      expect(keeper.live, [sync.epoch]);
    },
  );

  test('carryOn finishes an upload that was interrupted', () async {
    final a = await _signedInDevice(server);
    addTearDown(a.close);
    final keeper = RecordingKeeper();
    final placeholder = await OnlineKeys.fromDataKey(List<int>.filled(32, 1));
    await addTask(a.db, 't1', 'Kept');
    final first = OnlineSync(
      db: a.db,
      api: a.api,
      clock: a.clock,
      userId: a.userId,
      epoch: 0,
      keys: placeholder,
      deviceName: a.name,
      browser: false,
      kdf: const FastKdf(),
      keeper: keeper,
    );
    server.failPushes = 1;
    await expectLater(
      first.uploadFirstCopy('a long passphrase', onProgress: (_) {}),
      throwsA(isA<OnlineException>()),
    );
    first.dispose();
    final kept = keeper.lastPrepared!;
    final second = OnlineSync(
      db: a.db,
      api: a.api,
      clock: a.clock,
      userId: a.userId,
      epoch: 0,
      keys: placeholder,
      deviceName: a.name,
      browser: false,
      kdf: const FastKdf(),
      keeper: keeper,
      prepared: kept,
    );
    addTearDown(second.dispose);
    await second.carryOn(onProgress: (_) {});
    expect(server.liveEpoch(a.userId)!.epoch, second.epoch);
    expect(server.itemsOf(a.userId, second.epoch), isNotEmpty);
    expect(keeper.live, contains(second.epoch));
  });

  test(
    'a lost push answer then a change back sends the old text again',
    () async {
      final a = await newAccount(server);
      addTearDown(a.close);
      final b = await joinAccount(server, a, name: 'Phone B');
      addTearDown(b.close);

      await addTask(a.db, 't1', 'T0');
      await a.syncNow();
      await b.syncNow();

      await setTaskTitle(a.db, 't1', 'T1');
      server.losePushAnswers = 1;
      await a.syncNow();
      expect(a.sync!.state.waiting, 1);

      await setTaskTitle(a.db, 't1', 'T0');
      await a.syncNow();
      await b.syncNow();
      expect(await taskTitle(b.db, 't1'), 'T0');
    },
  );

  test('changes and deletions made while following was off travel', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    final b = await joinAccount(server, a, name: 'Phone B');
    addTearDown(b.close);

    await addTask(a.db, 't1', 'One');
    await addTask(a.db, 't2', 'Two');
    await a.syncNow();
    await b.syncNow();

    await a.sync!.disableFollowing();
    await setTaskTitle(a.db, 't1', 'Changed off');
    await deleteTask(a.db, 't2');
    await a.sync!.enableFollowing();
    await a.syncNow();
    await b.syncNow();

    expect(await taskTitle(b.db, 't1'), 'Changed off');
    expect(await taskTitle(b.db, 't2'), isNull);
  });

  test(
    'a fresh phone keeps its own defaults and takes the online settings',
    () async {
      final a = await newAccount(server);
      addTearDown(a.close);
      await _putSetting(a.db, 'theme', 'dark');
      await _putSetting(a.db, 'userName', 'Sam');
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
      expect(await _getSetting(b.db, 'theme'), 'auto');
      expect(await _getSetting(b.db, 'knownFoodProducts'), isNull);
      expect(await _getSetting(b.db, 'userName'), isNull);
      // A setting that only the fresh phone has.
      await _putSetting(b.db, 'knownFoodProducts', 'pasta');

      final unlocked = await OnlineSync.unlockCopy(
        api: b.api,
        userId: b.userId,
        passphrase: a.passphrase,
        kdf: const FastKdf(),
      );
      b.epoch = unlocked!.epoch;
      b.keys = unlocked.keys;
      b.attach();
      await b.sync!.join(replace: false);
      await a.syncNow();

      // The online copy wins for a row both have.
      expect(await _getSetting(b.db, 'theme'), 'dark');
      // A row only online has is pulled.
      expect(await _getSetting(b.db, 'userName'), 'Sam');
      // A row only on the fresh phone is joined into the copy.
      expect(await _getSetting(b.db, 'knownFoodProducts'), 'pasta');
      expect(await _getSetting(a.db, 'knownFoodProducts'), 'pasta');
    },
  );

  test('a sync with nothing new does not wake settings watchers', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    var emissions = 0;
    final sub = a.db.select(a.db.settings).watch().listen((_) => emissions++);
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    emissions = 0;

    await a.syncNow();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(emissions, 0);
  });

  test('waiting count leaves out change log and chat rows', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await a.sync!.start();
    addTearDown(a.sync!.dispose);

    await a.db.customInsert(
      'INSERT INTO change_logs (id, seq, at_utc, day, zone, who, kind, summary) '
      "VALUES ('c1', 1, '2026-12-24T00:00:00Z', '2026-12-24', 'UTC', "
      "'user', 'task', 'Did')",
      updates: {a.db.changeLogs},
    );
    await _waitFor(() => a.sync!.state.waiting == 1);

    await a.db.customInsert(
      'INSERT INTO chat_messages (id, seq, at_utc, who) '
      "VALUES ('m1', 1, '2026-12-24T00:00:00Z', 'me')",
      updates: {a.db.chatMessages},
    );
    await _waitFor(() => a.sync!.state.waiting == 1);

    await addTask(a.db, 't1', 'One');
    await _waitFor(() => a.sync!.state.waiting == 1);

    await addTask(a.db, 't2', 'Two');
    await _waitFor(() => a.sync!.state.waiting == 2);
  });

  test('cache gets pulled rows, waiting marks and restore rebuilds', () async {
    final a = await newAccount(server);
    addTearDown(a.close);
    await addTask(a.db, 't1', 'Pulled');
    await a.syncNow();

    final b = TestDevice(
      server,
      name: 'Browser B',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
      browser: true,
    );
    addTearDown(b.close);
    final cache = RecordingCache();
    b.cache = cache;
    await b.signIn();
    final unlocked = await OnlineSync.unlockCopy(
      api: b.api,
      userId: b.userId,
      passphrase: a.passphrase,
      kdf: const FastKdf(),
    );
    b.epoch = unlocked!.epoch;
    b.keys = unlocked.keys;
    b.attach();
    await b.sync!.start();
    addTearDown(b.sync!.dispose);
    await b.sync!.enableFollowing(joining: true);
    await b.syncNow();
    expect(cache.pulledCalls, isNotEmpty);
    final pulled = cache.pulledCalls.last;
    expect(pulled.rows.map((r) => r.k), isNotEmpty);
    expect(pulled.cursor, greaterThan(0));

    await addTask(b.db, 'local', 'Waiting');
    await _waitFor(
      () =>
          cache.waitingCalls.isNotEmpty &&
          cache.waitingCalls.last.rows.isNotEmpty,
    );
    expect(cache.waitingCalls.last.rows, hasLength(1));
    final waitingRows = cache.waitingCalls.last.rows;

    await b.syncNow();
    expect(cache.waitingCalls.last.rows, isEmpty);

    // Restore into a fresh database with no network.
    final c = TestDevice(
      server,
      name: 'Browser C',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
      browser: true,
    );
    addTearDown(c.close);
    await c.api.signIn(a.email, a.password);
    c.userId = c.tokens.value!.userId;
    c.epoch = a.epoch;
    c.keys = a.keys;
    c.attach();
    server.offline = true;
    var lastProgress = 0.0;
    await c.sync!.restore(
      rows: pulled.rows,
      cursor: pulled.cursor,
      waiting: waitingRows,
      onProgress: (value) => lastProgress = value,
    );
    expect(lastProgress, 1.0);
    expect(await taskTitle(c.db, 't1'), 'Pulled');
    expect(await taskTitle(c.db, 'local'), 'Waiting');
    expect(await _getSetting(c.db, 'online.cursor'), isNotNull);
    expect(await _stateInt(c.db, 'following'), 1);
    server.offline = false;
  });
}
