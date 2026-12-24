import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/online_core.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:drift/drift.dart' show Variable;

import '../core/fake_server.dart';
import '../core/sync_helpers.dart' show FastKdf;

/// Secure storage kept in memory.
class MemoryOnlineStore implements OnlineSecretStore {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Storage that cannot be read, as a broken Keystore would be.
class UnreadableOnlineStore implements OnlineSecretStore {
  @override
  Future<String?> read(String key) async => throw StateError('unreadable');

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

/// One fake server, one database and one secure store for a phone.
final class PhoneWorld {
  PhoneWorld({DateTime? now}) {
    server = FakeServer(now: now == null ? null : () => now);
    clock = AppClock(clock: () => server.now);
  }

  late final FakeServer server;
  late final AppClock clock;
  final AuroraDatabase db = AuroraDatabase.memory();
  final MemoryOnlineStore store = MemoryOnlineStore();
  final List<PhoneOnlineAccount> accounts = <PhoneOnlineAccount>[];

  PhoneOnlineAccount account({
    String deviceName = 'Pixel test',
    OnlineSecretStore? storage,
    PhoneEngineFactory? engineFactory,
    Duration credentialLifetime = const Duration(minutes: 15),
  }) => accountOn(
    db: db,
    store: storage ?? store,
    deviceName: deviceName,
    engineFactory: engineFactory,
    credentialLifetime: credentialLifetime,
  );

  PhoneOnlineAccount accountOn({
    required AuroraDatabase db,
    required OnlineSecretStore store,
    String deviceName = 'Pixel test',
    PhoneEngineFactory? engineFactory,
    Duration credentialLifetime = const Duration(minutes: 15),
  }) {
    final PhoneOnlineAccount account = PhoneOnlineAccount(
      db: db,
      clock: clock,
      store: store,
      deviceName: deviceName,
      kdf: const FastKdf(),
      client: server,
      timing: const OnlineSyncTiming(
        changeDelay: Duration(milliseconds: 1),
        period: Duration(milliseconds: 100),
        retryDelays: <Duration>[
          Duration(milliseconds: 5),
          Duration(milliseconds: 10),
          Duration(milliseconds: 20),
          Duration(milliseconds: 30),
        ],
      ),
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      address: 'aurora.example.test',
      credentialLifetime: credentialLifetime,
      announceEngine: false,
      engineFactory: engineFactory,
    );
    accounts.add(account);
    return account;
  }

  Future<void> close() async {
    for (final PhoneOnlineAccount account in accounts) {
      await account.dispose();
    }
    await db.close();
    server.close();
  }
}

/// Waits until [check] is true, then returns. Fails after [timeout].
Future<void> waitUntil(
  FutureOr<bool> Function() check, {
  Duration timeout = const Duration(seconds: 5),
  String reason = 'condition',
}) async {
  final Stopwatch watch = Stopwatch()..start();
  while (!await check()) {
    if (watch.elapsed > timeout) {
      throw StateError('Timed out waiting for $reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Inserts a task the way the app does before the first upload.
Future<void> addTask(
  AppClock clock,
  AuroraDatabase db,
  String id,
  String title,
) async {
  final String now = clock.now().toUtc().toIso8601String();
  await db.customInsert(
    'INSERT INTO tasks (id, title, day, reminder_lead_minutes, repeat, done, '
    'source, created_at_utc, updated_at_utc) VALUES (?, ?, ?, 0, \'\', 0, '
    "'user', ?, ?)",
    variables: <Variable<Object>>[
      Variable<String>(id),
      Variable<String>(title),
      Variable<String>(clock.today()),
      Variable<String>(now),
      Variable<String>(now),
    ],
    updates: {db.tasks},
  );
}

/// A small engine for tests where the real move cannot finish yet. It can
/// answer a carry-on and records every lifecycle call.
final class FakePhoneEngine implements PhoneEngine {
  FakePhoneEngine({
    required this.keeper,
    this.carryMove,
    this.carryKey,
    this.failCarry = false,
    this.prepareOnUpload,
    this.uploadGate,
    this.carryGate,
  });

  final OnlineKeeper? keeper;
  final OnlineMove? carryMove;
  final List<int>? carryKey;
  final bool failCarry;
  final PreparedCopy? prepareOnUpload;
  final Completer<void>? uploadGate;
  final Completer<void>? carryGate;

  OnlineState _state = const OnlineState(stage: OnlineStage.synced);
  final StreamController<OnlineState> _changes =
      StreamController<OnlineState>.broadcast(sync: true);

  final List<String> calls = <String>[];
  bool disposed = false;
  bool started = false;
  int resumeCalls = 0;

  @override
  OnlineState get state => _state;

  @override
  Stream<OnlineState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  @override
  int get epoch => 0;

  @override
  List<int>? get dataKey => null;

  void setState(OnlineState next) {
    _state = next;
    if (!_changes.isClosed) _changes.add(next);
  }

  @override
  Future<void> start() async {
    started = true;
    calls.add('start');
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
    calls.add('resume');
  }

  @override
  void setOnScreen(bool onScreen) => calls.add('screen:$onScreen');

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }

  @override
  Future<void> enableFollowing() async {
    calls.add('enableFollowing');
  }

  @override
  Future<void> disableFollowing() async {
    calls.add('disableFollowing');
  }

  @override
  Future<void> uploadFirstCopy(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    calls.add('uploadFirstCopy');
    onProgress(0.1);
    if (prepareOnUpload != null) {
      await keeper?.copyPrepared(prepareOnUpload!);
    }
    if (uploadGate != null) await uploadGate!.future;
    onProgress(1);
  }

  @override
  Future<void> changePassphrase(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    calls.add('changePassphrase');
  }

  @override
  Future<void> carryOn({required void Function(double) onProgress}) async {
    calls.add('carryOn');
    onProgress(0.5);
    if (carryGate != null) await carryGate!.future;
    if (failCarry) {
      throw const OnlineException(OnlineProblem.offline);
    }
    if (carryKey != null) {
      await keeper?.copyLive(1, carryKey!);
    } else if (carryMove == OnlineMove.newPassphrase) {
      await keeper?.copyLive(1, List<int>.filled(32, 2));
    }
    onProgress(1);
  }

  @override
  Future<void> join({required bool replace}) async {
    calls.add('join:$replace');
  }

  @override
  void dispose() {
    disposed = true;
    if (!_changes.isClosed) _changes.close();
  }
}
