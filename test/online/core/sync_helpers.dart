// Test harness for the sync engine: devices on memory databases, one fake
// server, and a fast KDF so the tests spend no time on a million rounds.
import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/core/keeping.dart';
import 'package:aurora/online/core/rows.dart';
import 'package:aurora/online/core/sync.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import 'fake_server.dart';

/// Same PBKDF2, far fewer rounds, and the KDF info still says 1,000,000.
final class FastKdf implements Kdf {
  const FastKdf();

  @override
  Future<List<int>> deriveKey({
    required List<int> passphrase,
    required List<int> salt,
    required int rounds,
  }) {
    return const Pbkdf2Kdf().deriveKey(
      passphrase: passphrase,
      salt: salt,
      rounds: rounds ~/ 500000,
    );
  }
}

class MemoryTokenStore implements TokenStore {
  OnlineTokens? value;

  @override
  Future<OnlineTokens?> read() async => value;

  @override
  Future<void> save(OnlineTokens tokens) async => value = tokens;

  @override
  Future<void> clear() async => value = null;
}

/// One device's connection: it can be taken offline without touching the
/// other devices.
class DeviceHttpClient extends http.BaseClient {
  DeviceHttpClient(this.server);

  final FakeServer server;
  bool offline = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (offline) throw http.ClientException('This device is offline');
    return server.send(request);
  }
}

/// One phone or browser in a test.
class TestDevice {
  TestDevice(
    this.server, {
    required this.name,
    required this.email,
    required this.password,
    required this.passphrase,
    this.browser = false,
    this.timing = const OnlineSyncTiming(),
  }) : db = AuroraDatabase.memory();

  final FakeServer server;
  final String name;
  final String email;
  final String password;
  String passphrase;
  final bool browser;
  final OnlineSyncTiming timing;
  final AuroraDatabase db;
  final MemoryTokenStore tokens = MemoryTokenStore();
  late final DeviceHttpClient client = DeviceHttpClient(server);

  bool get offline => client.offline;
  set offline(bool value) => client.offline = value;

  late final OnlineApi api = OnlineApi(
    baseUrl: 'https://online.example.test',
    publicKey: 'public-key',
    client: client,
    tokens: tokens,
    now: () => server.now,
    timeout: const Duration(seconds: 2),
  );

  OnlineSync? sync;
  int epoch = 0;
  OnlineKeys? keys;
  String userId = '';
  OnlineKeeper? keeper;
  OnlineCache? cache;
  PreparedCopy? prepared;
  final AppClock clock = AppClock(clock: () => DateTime.now().toUtc());

  Future<void> signIn() async {
    await api.signIn(email, password);
    userId = tokens.value!.userId;
    await api.hello(name, browser ? 'browser' : 'phone');
  }

  OnlineSync _newSync(int epoch, OnlineKeys keys) => OnlineSync(
    db: db,
    api: api,
    clock: clock,
    userId: userId,
    epoch: epoch,
    keys: keys,
    deviceName: name,
    browser: browser,
    kdf: const FastKdf(),
    timing: timing,
    keeper: keeper,
    cache: cache,
    prepared: prepared,
  );

  /// Make the first copy on this device from whatever it holds.
  Future<void> startCopy({
    String? withPassphrase,
    void Function(double)? onProgress,
  }) async {
    final placeholder = await OnlineKeys.fromDataKey(List<int>.filled(32, 1));
    sync = _newSync(0, placeholder);
    await sync!.uploadFirstCopy(
      withPassphrase ?? passphrase,
      onProgress: onProgress ?? (_) {},
    );
    epoch = sync!.epoch;
    keys = sync!.keys;
  }

  /// Read the online copy's keys with [passphrase]. False when it does not
  /// open.
  Future<bool> unlock(String passphrase) async {
    final state = await api.state();
    final copy = state.copy;
    if (copy == null) return false;
    try {
      final unlocked = await OnlineSync.unlockCopy(
        api: api,
        userId: userId,
        passphrase: passphrase,
        kdf: const FastKdf(),
      );
      if (unlocked == null) return false;
      epoch = unlocked.epoch;
      keys = unlocked.keys;
      return true;
    } on OnlineException catch (error) {
      if (error.problem == OnlineProblem.wrongPassphrase) return false;
      rethrow;
    }
  }

  /// Build the engine after [unlock].
  void attach() {
    sync = _newSync(epoch, keys!);
  }

  /// Unlock and take part: keep what is here and add what is online.
  Future<void> join(String passphrase) async {
    if (!await unlock(passphrase)) {
      throw StateError('the passphrase did not open the copy');
    }
    attach();
    await sync!.enableFollowing();
    await sync!.syncNow();
  }

  Future<void> syncNow() async {
    await sync!.syncNow();
  }

  Future<void> close() async {
    sync?.dispose();
    await db.close();
  }
}

/// Sign up a user on the fake server and return its first device.
Future<TestDevice> newAccount(
  FakeServer server, {
  String email = 'sam@example.com',
  String password = 'correct horse',
  String passphrase = 'a long passphrase',
  String name = 'Phone A',
  String? emailPrefix,
  OnlineSyncTiming timing = const OnlineSyncTiming(),
}) async {
  final device = TestDevice(
    server,
    name: name,
    email: email,
    password: password,
    passphrase: passphrase,
    timing: timing,
  );
  await device.api.signUp(email, password, redirectTo: 'https://aurora.test');
  server.confirm(email);
  await device.signIn();
  await device.startCopy(withPassphrase: passphrase);
  return device;
}

/// A second device for the same account, after [join].
Future<TestDevice> joinAccount(
  FakeServer server,
  TestDevice first, {
  required String name,
  bool browser = false,
  OnlineSyncTiming timing = const OnlineSyncTiming(),
}) async {
  final device = TestDevice(
    server,
    name: name,
    email: first.email,
    password: first.password,
    passphrase: first.passphrase,
    browser: browser,
    timing: timing,
  );
  await device.signIn();
  await device.join(first.passphrase);
  return device;
}

/// Set a sync mark's stamp by hand (and keep last_stamp in step), so a test
/// can say which change is newer without waiting for the clock.
Future<void> setMarkStamp(
  AuroraDatabase db,
  String table,
  List<Object?> pk,
  int stamp,
) async {
  await db.customStatement(
    'UPDATE sync_marks SET stamp = ? WHERE tbl = ? AND pk = ?',
    <Object?>[stamp, table, encodePk(pk)],
  );
  await db.customStatement(
    'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
    <Object?>[stamp],
  );
}

Future<SyncMark?> markOf(
  AuroraDatabase db,
  String table,
  List<Object?> pk,
) async {
  final rows = await (db.select(
    db.syncMarks,
  )..where((m) => m.tbl.equals(table) & m.pk.equals(encodePk(pk)))).get();
  return rows.isEmpty ? null : rows.single;
}

/// Every row of every followed table, for comparing two devices.
Future<Map<String, List<Map<String, Object?>>>> allRows(
  AuroraDatabase db, {
  bool includeDeviceSettings = false,
}) async {
  final schema = await SyncSchema.load(db);
  final out = <String, List<Map<String, Object?>>>{};
  for (final table in schema.tables) {
    final columns = table.columns.map((column) => '"$column"').join(', ');
    final rows = await db
        .customSelect(
          'SELECT $columns FROM "${table.name}" '
          'ORDER BY ${table.primaryKey.map((c) => '"$c"').join(', ')}',
        )
        .get();
    final list = <Map<String, Object?>>[];
    for (final row in rows) {
      final map = <String, Object?>{
        for (final column in table.columns) column: row.data[column],
      };
      if (table.isSettings && !includeDeviceSettings) {
        final key = map['key'];
        if (key is String && isDeviceOnlySetting(key)) continue;
      }
      list.add(map);
    }
    out[table.name] = list;
  }
  return out;
}

/// No child row may point at a parent that is not there.
Future<void> expectForeignKeysIntact(AuroraDatabase db) async {
  final schema = await SyncSchema.load(db);
  for (final parent in schema.tables) {
    for (final fk in parent.referencedBy) {
      final rows = await db
          .customSelect(
            'SELECT count(*) AS n FROM "${fk.child}" c '
            'WHERE c."${fk.column}" IS NOT NULL AND NOT EXISTS ('
            'SELECT 1 FROM "${parent.name}" p '
            'WHERE p."${fk.parentColumn}" = c."${fk.column}")',
          )
          .getSingle();
      if (rows.read<int>('n') != 0) {
        throw StateError(
          '${fk.child}.${fk.column} points at a missing ${fk.parent}',
        );
      }
    }
  }
}

/// Insert a task the quick way; returns its id.
Future<String> addTask(AuroraDatabase db, String id, String title) async {
  await db.customInsert(
    'INSERT INTO tasks (id, title, day, reminder_lead_minutes, repeat, done, '
    'source, created_at_utc, updated_at_utc) VALUES (?, ?, ?, 0, \'\', 0, '
    "'user', '2026-12-24T00:00:00Z', '2026-12-24T00:00:00Z')",
    variables: [
      Variable<String>(id),
      Variable<String>(title),
      Variable<String>('2026-12-24'),
    ],
    updates: {db.tasks},
  );
  return id;
}

/// The text of one row in a table, or null.
Future<String?> taskTitle(AuroraDatabase db, String id) async {
  final rows = await (db.select(db.tasks)..where((t) => t.id.equals(id))).get();
  return rows.isEmpty ? null : rows.single.title;
}

Future<void> setTaskTitle(AuroraDatabase db, String id, String title) async {
  await (db.update(db.tasks)..where((t) => t.id.equals(id))).write(
    TasksCompanion(title: Value<String>(title)),
  );
}

Future<void> deleteTask(AuroraDatabase db, String id) async {
  await (db.delete(db.tasks)..where((t) => t.id.equals(id))).go();
}

/// Builds one valid row for any followed table, pointing foreign keys at a
/// parent row that is already there.
class SampleRows {
  SampleRows(this.db, this.schema);

  final AuroraDatabase db;
  final SyncSchema schema;
  final Map<String, List<Map<String, Object?>>> rows =
      <String, List<Map<String, Object?>>>{};

  Future<Map<String, Object?>> insert(
    String name, {
    int n = 1,
    Map<String, Object?>? override,
  }) async {
    final table = schema[name]!;
    final row = <String, Object?>{};
    for (final column in table.columns) {
      final fk = table.references
          .where((reference) => reference.column == column)
          .firstOrNull;
      if (fk != null) {
        row[column] = (rows[fk.parent] ?? const <Map<String, Object?>>[])
            .map((parent) => parent[fk.parentColumn])
            .firstOrNull;
        continue;
      }
      final type = table.types[column];
      if (table.primaryKey.contains(column)) {
        row[column] = type == DriftSqlType.int ? n : '${name}_$column$n';
      } else if (type == DriftSqlType.bool) {
        row[column] = false;
      } else if (type == DriftSqlType.int) {
        row[column] = 0;
      } else if (type == DriftSqlType.double) {
        row[column] = 0.0;
      } else {
        row[column] = '${name}_$column$n';
      }
    }
    if (override != null) row.addAll(override);
    await writeRow(db, schema, name, row);
    (rows[name] ??= <Map<String, Object?>>[]).add(row);
    return row;
  }

  Future<void> insertAll({int n = 1}) async {
    for (final table in schema.tables) {
      await insert(table.name, n: n);
    }
  }
}
