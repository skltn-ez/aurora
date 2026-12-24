import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_host.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final class _OtherSchema extends GeneratedDatabase {
  _OtherSchema(super.connection);

  @override
  int get schemaVersion => 999;

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables =>
      const <TableInfo<Table, dynamic>>[];
}

void main() {
  late LinkEnv env;
  late LinkClient client;
  late AuroraDatabase remote;
  late DatabaseConnection connection;

  setUp(() async {
    env = LinkEnv();
    await env.start();
    client = env.client();
    await client.connect(env.host.state.code!);
    await waitFor(() => client.state.stage == BrowserLinkStage.connected);
    connection = client.session!.database;
    remote = AuroraDatabase(connection);
  });

  tearDown(() async {
    await env.dispose();
  });

  test('a client repository write shows in a phone stream', () async {
    final AppClock clock = AppClock(clock: () => env.now);
    final TaskRepository tasks = TaskRepository(remote, clock);
    final Completer<void> seen = Completer<void>();
    final StreamSubscription<List<Task>> sub = env.db
        .select(env.db.tasks)
        .watch()
        .listen((List<Task> rows) {
          if (rows.any((Task t) => t.title == 'From the laptop')) {
            if (!seen.isCompleted) seen.complete();
          }
        });
    addTearDown(sub.cancel);

    await tasks.createTask(
      title: 'From the laptop',
      day: '2026-12-24',
      who: 'web',
    );
    await seen.future.timeout(const Duration(seconds: 5));
  });

  test('a phone repository write shows in a client stream', () async {
    final AppClock clock = AppClock(clock: () => env.now);
    final TaskRepository tasks = TaskRepository(env.db, clock);
    final Completer<void> seen = Completer<void>();
    final StreamSubscription<List<Task>> sub = remote
        .select(remote.tasks)
        .watch()
        .listen((List<Task> rows) {
          if (rows.any((Task t) => t.title == 'From the phone')) {
            if (!seen.isCompleted) seen.complete();
          }
        });
    addTearDown(sub.cancel);

    await tasks.createTask(
      title: 'From the phone',
      day: '2026-12-24',
      who: 'user',
    );
    await seen.future.timeout(const Duration(seconds: 5));
  });

  test('an undo on the client undoes on the phone', () async {
    final AppClock clock = AppClock(clock: () => env.now);
    final TaskRepository tasks = TaskRepository(remote, clock);
    final HistoryRepository history = HistoryRepository(remote, clock);

    final UndoableAction handle = await history.runUndoable(() async {
      await tasks.createTask(title: 'Undo me', day: '2026-12-24', who: 'web');
    });
    final List<Task> before = await env.db.select(env.db.tasks).get();
    expect(before.any((Task t) => t.title == 'Undo me'), isTrue);

    final UndoResult result = await history.undoAction(handle);
    expect(result, isA<UndoApplied>());
    final List<Task> after = await env.db.select(env.db.tasks).get();
    expect(after.any((Task t) => t.title == 'Undo me'), isFalse);
  });

  test('table updates do not echo forever', () async {
    int phoneUpdates = 0;
    int browserUpdates = 0;
    final StreamSubscription<Set<TableUpdate>> phoneSub = env.db
        .tableUpdates()
        .listen((_) => phoneUpdates++);
    final StreamSubscription<Set<TableUpdate>> browserSub = remote
        .tableUpdates()
        .listen((_) => browserUpdates++);
    addTearDown(phoneSub.cancel);
    addTearDown(browserSub.cancel);

    await remote
        .into(remote.settings)
        .insert(const Setting(key: 'echo', type: 'text', value: '1'));
    await waitFor(() => phoneUpdates > 0 && browserUpdates > 0);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final int settledPhone = phoneUpdates;
    final int settledBrowser = browserUpdates;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(phoneUpdates, settledPhone);
    expect(browserUpdates, settledBrowser);
    expect(settledPhone, lessThan(6));
    expect(settledBrowser, lessThan(6));
  });

  test('a transaction cut by a dead socket is rolled back', () async {
    final Completer<void> started = Completer<void>();
    Object? failure;
    final Future<void> running = remote
        .transaction(() async {
          await remote
              .into(remote.settings)
              .insert(
                const Setting(key: 'in flight', type: 'text', value: 'x'),
              );
          started.complete();
          await Future<void>.delayed(const Duration(milliseconds: 150));
        })
        .then<void>(
          (_) {},
          onError: (Object e) {
            failure = e;
          },
        );
    await started.future;
    await env.host.dropConnectionsForTest();
    await running.timeout(const Duration(seconds: 5));
    expect(failure, isNotNull);

    await waitFor(
      () =>
          client.state.stage == BrowserLinkStage.connected &&
          client.session != null,
    );
    final List<Setting> rows = await env.db.select(env.db.settings).get();
    expect(rows.any((Setting r) => r.key == 'in flight'), isFalse);
    // The reconnect gives a fresh connection; a later write works again.
    final AuroraDatabase fresh = AuroraDatabase(client.session!.database);
    await fresh
        .into(fresh.settings)
        .insert(const Setting(key: 'after', type: 'text', value: 'ok'));
    final List<Setting> later = await env.db.select(env.db.settings).get();
    expect(later.any((Setting r) => r.key == 'after'), isTrue);
  });

  test('the browser cannot run PRAGMA, VACUUM, ATTACH or DETACH', () async {
    for (final String sql in <String>[
      'PRAGMA foreign_keys = OFF',
      'PRAGMA table_info(tasks)',
      'VACUUM',
      "ATTACH DATABASE ':memory:' AS other",
      "DETACH DATABASE other",
    ]) {
      await expectLater(
        remote.customStatement(sql),
        throwsA(anything),
        reason: sql,
      );
    }
    // Normal statements still work.
    final rows = await remote.customSelect('SELECT 1 AS one').get();
    expect(rows.single.read<int>('one'), 1);
  });

  test('only one statement about rows may cross the link', () {
    for (final String sql in <String>[
      'SELECT 1',
      ' select * from tasks;',
      'WITH a AS (SELECT 1) SELECT * FROM a',
      "INSERT INTO settings (key, value) VALUES ('a;b', 'it''s -- /* fine')",
      'UPDATE "tasks" SET title = ?; ',
      'DELETE FROM [tasks] WHERE id = ?',
      'REPLACE INTO `tasks` (id) VALUES (?)',
    ]) {
      expect(linkStatementAllowed(sql), isTrue, reason: sql);
    }
    for (final String sql in <String>[
      '',
      'CREATE TRIGGER x AFTER INSERT ON tasks BEGIN DELETE FROM habits; END',
      'CREATE TABLE x (a)',
      'DROP TABLE tasks',
      'ALTER TABLE tasks ADD COLUMN x',
      'REINDEX',
      'BEGIN',
      '/* */ PRAGMA foreign_keys = OFF',
      '-- \nDROP TABLE tasks',
      'SELECT 1; DROP TABLE tasks',
      'SELECT 1 /* x */',
      "SELECT 'open",
      "SELECT '\\'; DROP TABLE tasks; --'",
      'SELECTED',
      'EXPLAIN SELECT 1',
    ]) {
      expect(linkStatementAllowed(sql), isFalse, reason: sql);
    }
  });

  test('a different schema version is refused', () async {
    final _OtherSchema stale = _OtherSchema(connection);
    Object? failure;
    try {
      await stale.customSelect('SELECT 1').get();
    } catch (e) {
      failure = e;
    }
    expect(failure, isNotNull);
    // The phone's database was never migrated or touched by the other schema.
    final List<Setting> rows = await env.db.select(env.db.settings).get();
    expect(rows, isNotEmpty);
  });
}
