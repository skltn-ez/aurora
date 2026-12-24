/// Aurora online: one sync engine for the phone and the browser.
///
/// It pulls the server's rows into the database in one transaction with
/// `applying` on, pushes dirty marks in batches, follows the timing rules in
/// docs/ONLINE.md and can upload a fresh copy or a new passphrase, starting
/// over if the app closes before the commit.
library;

import 'dart:async';

import 'package:drift/drift.dart';

import '../../data/aurora_database.dart';
import '../../data/time.dart';
import '../online_ports.dart';
import 'api.dart';
import 'crypto.dart';
import 'keeping.dart';
import 'rows.dart';

/// How often the engine runs.
final class OnlineSyncTiming {
  const OnlineSyncTiming({
    this.changeDelay = const Duration(seconds: 2),
    this.period = const Duration(seconds: 20),
    this.retryDelays = const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 45),
      Duration(minutes: 2),
    ],
  });

  /// After a change here.
  final Duration changeDelay;

  /// While Aurora is on screen.
  final Duration period;

  /// After a failure: 5 s, 15 s, 45 s, then every 2 minutes.
  final List<Duration> retryDelays;
}

/// What one pull found and did.
final class OnlinePullOutcome {
  const OnlinePullOutcome({
    required this.received,
    required this.applied,
    required this.skipped,
    required this.head,
  });

  final int received;
  final int applied;

  /// Rows that did not open or did not match their name.
  final int skipped;
  final int head;
}

/// One device's pending repair, used while applying.
final class _Op {
  _Op({required this.opened, required this.position});

  final OpenedRow opened;
  final int position;
}

/// The state of one copy on the server, updated as sync runs.
final class OnlineSync {
  OnlineSync({
    required this.db,
    required this.api,
    required this.clock,
    required String userId,
    required int epoch,
    required OnlineKeys keys,
    required this.deviceName,
    required this.browser,
    Kdf kdf = const Pbkdf2Kdf(),
    this.timing = const OnlineSyncTiming(),
    this.keeper,
    this.cache,
    this.prepared,
  }) : _userId = userId,
       _epoch = epoch,
       _keys = keys,
       _kdf = kdf;

  final AuroraDatabase db;
  final OnlineApi api;
  final AppClock clock;
  final String deviceName;
  final bool browser;
  final OnlineSyncTiming timing;
  final Kdf _kdf;

  /// Keeps the keys of a new copy. Null in tests that do not need it.
  final OnlineKeeper? keeper;

  /// Keeps locked rows between visits. Null on the phone.
  final OnlineCache? cache;

  /// A new copy that was not finished last time. [carryOn] finishes it.
  final PreparedCopy? prepared;

  final String _userId;
  int _epoch;
  OnlineKeys _keys;

  int get epoch => _epoch;
  OnlineKeys get keys => _keys;
  String get userId => _userId;

  static const String _clockOffsetKey = 'online.clockOffset';
  static const String _cursorKey = 'online.cursor';
  static const String _lastSyncedKey = 'online.lastSynced';

  Future<SyncSchema>? _schemaFuture;
  Future<SyncSchema> get _schema => _schemaFuture ??= SyncSchema.load(db);

  OnlineState _state = const OnlineState();
  final StreamController<OnlineState> _states =
      StreamController<OnlineState>.broadcast();

  OnlineProblem? _lastProblem;
  bool _signedOut = false;
  bool _moving = false;
  OnlineMove? _move;
  double _progress = 0;
  int _waiting = 0;
  DateTime? _lastSynced;
  bool _trying = false;
  bool _following = false;

  StreamSubscription<Set<TableUpdate>>? _changesSub;
  Timer? _changeTimer;
  Timer? _periodicTimer;
  Timer? _retryTimer;
  int _retryIndex = 0;
  bool _running = false;
  bool _again = false;
  Future<void>? _runFuture;
  bool _onScreen = false;
  bool _disposed = false;

  OnlineState get state => _state;
  Stream<OnlineState> watch() {
    // The first listener gets the stored count and time right away.
    unawaited(_reload());
    return _states.stream;
  }

  // -------------------------------------------------------------------
  // Settings that belong to this device

  Future<String?> _getSetting(String key) async {
    final rows = await db
        .customSelect(
          'SELECT value FROM settings WHERE key = ?',
          variables: <Variable>[Variable<String>(key)],
        )
        .get();
    return rows.isEmpty ? null : rows.first.read<String>('value');
  }

  Future<void> _putSetting(String key, String type, String value) async {
    await db.customInsert(
      'INSERT INTO settings (key, type, value) VALUES (?, ?, ?) '
      'ON CONFLICT (key) DO UPDATE SET type = excluded.type, '
      'value = excluded.value',
      variables: <Variable>[
        Variable<String>(key),
        Variable<String>(type),
        Variable<String>(value),
      ],
      updates: {db.settings},
    );
  }

  Future<void> _setApplying(bool value) async {
    await db.customStatement(
      'UPDATE sync_state SET applying = ? WHERE id = 1',
      <Object?>[value ? 1 : 0],
    );
  }

  Future<void> _setCursor(int epoch, int seq) async {
    await _putSetting(_cursorKey, 'string', '$epoch:$seq');
  }

  Future<int> _cursorFor(int epoch) async {
    final raw = await _getSetting(_cursorKey);
    if (raw == null) return 0;
    final parts = raw.split(':');
    if (parts.length != 2) return 0;
    if (int.tryParse(parts[0]) != epoch) return 0;
    return int.tryParse(parts[1]) ?? 0;
  }

  Future<int> _readStateInt(String column) async {
    final row = await db
        .customSelect('SELECT $column AS v FROM sync_state WHERE id = 1')
        .getSingle();
    return row.read<int>('v');
  }

  Future<void> _reload() async {
    await _loadFollowing();
    _lastSynced = await _readLastSynced();
    await _refreshWaiting();
    await _emit();
  }

  Future<DateTime?> _readLastSynced() async {
    final raw = await _getSetting(_lastSyncedKey);
    if (raw == null) return null;
    final ms = int.tryParse(raw);
    if (ms == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> _loadFollowing() async {
    final rows = await db.select(db.syncState).get();
    if (rows.isEmpty) return;
    _following = rows.single.following;
  }

  // -------------------------------------------------------------------
  // State for the screens

  Future<void> _refreshWaiting() async {
    final rows = await db
        .customSelect('SELECT tbl, pk FROM sync_marks WHERE dirty = 1')
        .get();
    var count = 0;
    for (final row in rows) {
      final tbl = row.read<String>('tbl');
      final pk = row.read<String>('pk');
      if (isDeviceOnlyMark(tbl, pk)) continue;
      count++;
    }
    _waiting = count;
  }

  Future<void> _emit() async {
    if (_disposed) return;
    final OnlineStage stage;
    if (_moving) {
      stage = OnlineStage.moving;
    } else if (_signedOut) {
      stage = OnlineStage.signedOut;
    } else if (!_following) {
      stage = OnlineStage.off;
    } else if (_lastProblem == OnlineProblem.offline) {
      stage = OnlineStage.waiting;
    } else if (_lastProblem == OnlineProblem.service) {
      stage = OnlineStage.failing;
    } else {
      stage = OnlineStage.synced;
    }
    _state = OnlineState(
      stage: stage,
      move: _moving ? _move : null,
      progress: _progress,
      waiting: _waiting,
      lastSynced: _lastSynced,
      trying: _trying,
      email: _state.email,
    );
    if (!_states.isClosed) _states.add(_state);
  }

  // -------------------------------------------------------------------
  // Starting and timing

  /// Begin reacting to local changes and start the 20 second rhythm if the
  /// screen is showing. Safe to call twice.
  Future<void> start() async {
    if (_changesSub != null) return;
    await _reload();
    _changesSub = db.tableUpdates().listen((_) async {
      if (_disposed || _moving) return;
      await _refreshWaiting();
      if (_waiting > 0) _scheduleChange();
      await _emit();
    });
    if (_onScreen) _startPeriodic();
  }

  bool get isRunning => _running;

  /// The app opened or came back.
  Future<void> resume() async {
    await start();
    await _runSync(userAsked: false);
  }

  /// The internet came back.
  Future<void> networkBack() async {
    await start();
    _retryTimer?.cancel();
    _retryIndex = 0;
    await _runSync(userAsked: false);
  }

  /// While Aurora is on screen, sync every 20 seconds.
  void setOnScreen(bool onScreen) {
    _onScreen = onScreen;
    if (onScreen) {
      _startPeriodic();
    } else {
      _periodicTimer?.cancel();
      _periodicTimer = null;
    }
  }

  void _startPeriodic() {
    if (_periodicTimer != null) return;
    _periodicTimer = Timer.periodic(timing.period, (_) {
      unawaited(_runSync(userAsked: false));
    });
  }

  void _scheduleChange() {
    _changeTimer?.cancel();
    _changeTimer = Timer(timing.changeDelay, () {
      unawaited(_runSync(userAsked: false));
    });
  }

  /// Try now, as the user asked.
  Future<void> syncNow() async {
    await _runSync(userAsked: true);
    final problem = _lastProblem;
    if (problem != null &&
        (problem == OnlineProblem.clock || problem == OnlineProblem.newerApp)) {
      throw OnlineException(problem);
    }
  }

  void dispose() {
    _disposed = true;
    _changesSub?.cancel();
    _changeTimer?.cancel();
    _periodicTimer?.cancel();
    _retryTimer?.cancel();
    _states.close();
  }

  /// Never two at once.
  Future<void> _runSync({required bool userAsked}) {
    if (_running) {
      _again = true;
      return _runFuture ?? Future<void>.value();
    }
    final completer = Completer<void>();
    _runFuture = completer.future;
    _running = true;
    _trying = userAsked;
    unawaited(_emit());
    unawaited(() async {
      try {
        await _doRun();
      } catch (_) {
        // _doRun handles the problems itself; this guards timers.
      } finally {
        _running = false;
        _trying = false;
        _runFuture = null;
        unawaited(_emit());
        completer.complete();
      }
    }());
    return completer.future;
  }

  Future<void> _doRun() async {
    await start();
    if (_moving) return;
    do {
      _again = false;
      try {
        await _withHello(() async {
          await pullApply();
          await push();
        });
        _lastProblem = null;
        _retryIndex = 0;
        _retryTimer?.cancel();
        _retryTimer = null;
        _lastSynced = clock.now().toUtc();
        await _saveLastSynced();
        await _refreshWaiting();
        await _emit();
      } on OnlineEpochException {
        _signedOut = true;
        _lastProblem = null;
        await _emit();
        return;
      } on OnlineException catch (problem) {
        if (problem.problem == OnlineProblem.signedOut) {
          _signedOut = true;
          _lastProblem = null;
        } else if (problem.problem == OnlineProblem.offline ||
            problem.problem == OnlineProblem.service) {
          _lastProblem = problem.problem;
          _scheduleRetry();
        } else if (problem.problem == OnlineProblem.clock) {
          // A stamp made while the device clock was wrong would be refused
          // forever, so move the pending changes to the corrected clock.
          _lastProblem = problem.problem;
          await _restampDirty();
        } else {
          _lastProblem = problem.problem;
        }
        await _emit();
        return;
      }
    } while (_again);
  }

  Future<void> _saveLastSynced() async {
    final synced = _lastSynced;
    if (synced == null) return;
    await db.transaction(() async {
      await _setApplying(true);
      await _putSetting(
        _lastSyncedKey,
        'int',
        '${synced.millisecondsSinceEpoch}',
      );
      await _setApplying(false);
    });
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    final delays = timing.retryDelays;
    final delay =
        delays[_retryIndex < delays.length ? _retryIndex : delays.length - 1];
    if (_retryIndex < delays.length - 1) _retryIndex++;
    _retryTimer = Timer(delay, () {
      unawaited(_runSync(userAsked: false));
    });
  }

  Future<T> _withHello<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on OnlineSayHelloException {
      await api.hello(deviceName, browser ? 'browser' : 'phone');
      return action();
    }
  }

  // -------------------------------------------------------------------
  // Clock

  Future<int> _deviceNowSql() async {
    final row = await db
        .customSelect(
          "SELECT CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER) AS v",
        )
        .getSingle();
    return row.read<int>('v');
  }

  Future<int> _nextStamp() async {
    final row = await db
        .customSelect('SELECT ${SyncSchema.nextStampSql} AS s')
        .getSingle();
    final stamp = row.read<int>('s');
    await db.customStatement(
      'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
      <Object?>[stamp],
    );
    return stamp;
  }

  /// Learn the difference between the server's clock and this device's, and
  /// re-stamp pending changes when the difference is a real clock error.
  Future<void> _learnClock(int serverNow) async {
    final deviceNow = await _deviceNowSql();
    final offset = serverNow - deviceNow;
    final stored = int.tryParse(await _getSetting(_clockOffsetKey) ?? '');
    if (stored != null && (stored - offset).abs() < 2000) return;
    final significant = stored == null
        ? offset.abs() > 5000
        : (stored - offset).abs() > 5000;
    await db.transaction(() async {
      await _setApplying(true);
      await _putSetting(_clockOffsetKey, 'int', '$offset');
      if (significant) {
        await _restampDirtyInTransaction();
      }
      await _setApplying(false);
    });
  }

  /// Give every pending change a fresh stamp on the corrected clock.
  Future<void> _restampDirty() async {
    await db.transaction(() async {
      await _setApplying(true);
      await _restampDirtyInTransaction();
      await _setApplying(false);
    });
  }

  Future<void> _restampDirtyInTransaction() async {
    // Start the corrected timeline from the server's clock, not from the
    // stamps the wrong clock handed out.
    await db.customStatement(
      'UPDATE sync_state SET last_stamp = 0 WHERE id = 1',
    );
    final rows = await db
        .customSelect('SELECT tbl, pk FROM sync_marks WHERE dirty = 1')
        .get();
    for (final row in rows) {
      final tbl = row.read<String>('tbl');
      final pk = row.read<String>('pk');
      if (tbl == 'settings' && isDeviceOnlyMark(tbl, pk)) {
        await _deleteMark(tbl, pk);
        continue;
      }
      final stamp = await _nextStamp();
      await db.customUpdate(
        'UPDATE sync_marks SET stamp = ? WHERE tbl = ? AND pk = ?',
        variables: <Variable>[
          Variable<int>(stamp),
          Variable<String>(tbl),
          Variable<String>(pk),
        ],
        updates: {db.syncMarks},
      );
    }
  }

  // -------------------------------------------------------------------
  // Marks

  Future<SyncMark?> _readMark(String tbl, String pk) async {
    final rows = await (db.select(
      db.syncMarks,
    )..where((m) => m.tbl.equals(tbl) & m.pk.equals(pk))).get();
    return rows.isEmpty ? null : rows.single;
  }

  Future<void> _setMark(
    String tbl,
    String pk, {
    required int stamp,
    required bool dirty,
    String? sent,
  }) async {
    await db.customUpdate(
      'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT (tbl, pk) DO UPDATE SET stamp = excluded.stamp, '
      'dirty = excluded.dirty, sent = COALESCE(excluded.sent, sync_marks.sent)',
      variables: <Variable>[
        Variable<String>(tbl),
        Variable<String>(pk),
        Variable<int>(stamp),
        Variable<int>(dirty ? 1 : 0),
        Variable<Object>(sent),
      ],
      updates: {db.syncMarks},
    );
  }

  Future<void> _deleteMark(String tbl, String pk) async {
    await db.customUpdate(
      'DELETE FROM sync_marks WHERE tbl = ? AND pk = ?',
      variables: <Variable>[Variable<String>(tbl), Variable<String>(pk)],
      updates: {db.syncMarks},
    );
  }

  // -------------------------------------------------------------------
  // Following

  /// Turn following on: every existing row is marked once with one stamp.
  Future<void> enableFollowing() async {
    final schema = await _schema;
    await db.transaction(() async {
      await _setApplying(true);
      final following = await _readStateInt('following');
      if (following == 0) {
        final stamp = await _nextStamp();
        for (final table in schema.tables) {
          if (table.isSettings) continue;
          final pkExpr = table.primaryKey
              .map((column) => '"$column"')
              .join(', ');
          final pkJson = table.primaryKey.length == 1
              ? 'json_array($pkExpr)'
              : 'json_array($pkExpr)';
          await db.customUpdate(
            'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) '
            'SELECT \'${table.name}\', $pkJson, ?, 1, NULL '
            'FROM "${table.name}" WHERE true '
            'ON CONFLICT (tbl, pk) DO UPDATE SET '
            'stamp = excluded.stamp, dirty = 1',
            variables: <Variable>[Variable<int>(stamp)],
            updates: {db.syncMarks},
          );
        }
        // Settings, minus the ones that belong to this device.
        final rows = await db.customSelect('SELECT key FROM settings').get();
        for (final row in rows) {
          final key = row.read<String>('key');
          if (isDeviceOnlySetting(key)) continue;
          await _setMark(
            'settings',
            encodePk(<Object?>[key]),
            stamp: stamp,
            dirty: true,
          );
        }
      }
      // Drop marks that only ever concerned this device.
      final marks = await db
          .customSelect("SELECT tbl, pk FROM sync_marks WHERE tbl = 'settings'")
          .get();
      for (final row in marks) {
        final pk = row.read<String>('pk');
        if (isDeviceOnlyMark('settings', pk)) {
          await _deleteMark('settings', pk);
        }
      }
      await db.customStatement(
        'UPDATE sync_state SET following = 1, applying = 0 WHERE id = 1',
      );
      await _setApplying(false);
      _following = true;
    });
    await _refreshWaiting();
    await _emit();
  }

  /// Stop following changes. The marks stay, so turning it on again only
  /// marks what exists then.
  Future<void> disableFollowing() async {
    await db.customStatement(
      'UPDATE sync_state SET following = 0 WHERE id = 1',
    );
    _following = false;
    await _emit();
  }

  // -------------------------------------------------------------------
  // Pull and apply

  Future<OnlineRemoteState> _remoteState() => _withHello(api.state);

  /// Read every page after the cursor and apply them in one transaction.
  Future<OnlinePullOutcome> pullApply() async {
    final schema = await _schema;
    final state = await _remoteState();
    await _learnClock(state.now);
    final copy = state.copy;
    if (copy == null || copy.epoch != _epoch) {
      throw const OnlineEpochException();
    }
    var after = await _cursorFor(_epoch);
    final rows = <OnlinePullRow>[];
    var head = copy.head;
    while (true) {
      final page = await _withHello(() => api.pull(_epoch, after));
      await _learnClock(page.now);
      head = page.head;
      if (page.rows.isEmpty) break;
      rows.addAll(page.rows);
      after = page.rows.last.seq;
      if (after >= page.head) break;
    }

    var applied = 0;
    var skipped = 0;
    final changed = <String>{};

    await db.transaction(() async {
      await _setApplying(true);
      // Rows are written parents first and deleted children first, and any
      // dangling child is repaired below, so foreign keys are checked at the
      // commit instead of on each statement.
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      final ops = <String, _Op>{};
      var index = 0;
      var highest = 0;
      for (final row in rows) {
        index++;
        if (index % 32 == 0) await Future<void>.delayed(Duration.zero);
        final opened = await openRow(
          keys: _keys,
          userId: _userId,
          epoch: _epoch,
          k: row.k,
          stamp: row.stamp,
          body: row.body,
        );
        if (opened == null) {
          skipped++;
          continue;
        }
        final table = schema[opened.table];
        if (table == null) {
          skipped++;
          continue;
        }
        if (opened.primaryKey.length != table.primaryKey.length) {
          skipped++;
          continue;
        }
        if (opened.stamp > highest) highest = opened.stamp;
        final pk = encodePk(opened.primaryKey);
        final key = '${opened.table}\u0000$pk';
        final previous = ops[key];
        if (previous != null && previous.opened.stamp >= opened.stamp) continue;
        ops[key] = _Op(opened: opened, position: table.position);
      }
      if (highest > 0) {
        await db.customStatement(
          'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
          <Object?>[highest],
        );
      }

      final ordered = ops.values.toList()
        ..sort((a, b) {
          final byTable = a.position.compareTo(b.position);
          if (byTable != 0) return byTable;
          return a.opened.stamp.compareTo(b.opened.stamp);
        });

      // Writes first, parents before children.
      for (final op in ordered) {
        if (op.opened.deleted) continue;
        final opened = op.opened;
        final table = schema[opened.table]!;
        final pk = encodePk(opened.primaryKey);
        final mark = await _readMark(opened.table, pk);
        if (mark != null && mark.stamp >= opened.stamp) continue;
        final local = await readRow(
          db,
          schema,
          opened.table,
          opened.primaryKey,
        );
        if (local != null &&
            hashText(
                  buildRowText(
                    table: opened.table,
                    primaryKey: opened.primaryKey,
                    data: local,
                  ),
                ) ==
                opened.textHash) {
          await _setMark(
            opened.table,
            pk,
            stamp: opened.stamp,
            dirty: false,
            sent: opened.textHash,
          );
          continue;
        }
        final row = <String, Object?>{
          for (var i = 0; i < table.primaryKey.length; i++)
            table.primaryKey[i]: opened.primaryKey[i],
          ...?opened.data,
        };
        await writeRow(db, schema, opened.table, row);
        changed.add(opened.table);
        await _setMark(
          opened.table,
          pk,
          stamp: opened.stamp,
          dirty: false,
          sent: opened.textHash,
        );
        applied++;
      }

      // Deletes, children before parents.
      final deletes = ordered
          .where((op) => op.opened.deleted)
          .toList()
          .reversed;
      for (final op in deletes) {
        final opened = op.opened;
        final table = schema[opened.table]!;
        final pk = encodePk(opened.primaryKey);
        final mark = await _readMark(opened.table, pk);
        if (mark != null && mark.stamp >= opened.stamp) continue;
        final removed = await _deleteWithDependents(
          schema,
          table,
          opened.primaryKey,
        );
        changed.addAll(removed);
        changed.add(table.name);
        await _setMark(
          opened.table,
          pk,
          stamp: opened.stamp,
          dirty: false,
          sent: opened.textHash,
        );
        applied++;
      }

      // Nothing may point at a missing row.
      final repairs = await _repairOrphans(schema);
      changed.addAll(repairs);

      await _setCursor(_epoch, after);
      await _setApplying(false);
    });

    if (changed.isNotEmpty) {
      db.markTablesUpdated([for (final name in changed) schema[name]!.info]);
    }
    await _refreshWaiting();
    await _emit();
    return OnlinePullOutcome(
      received: rows.length,
      applied: applied,
      skipped: skipped,
      head: head,
    );
  }

  /// Delete a parent and everything that only exists because of it. Returns
  /// the tables that changed.
  Future<Set<String>> _deleteWithDependents(
    SyncSchema schema,
    SyncTable table,
    List<Object?> primaryKey,
  ) async {
    final changed = <String>{};
    for (final fk in table.referencedBy) {
      final child = schema[fk.child];
      if (child == null) continue;
      final pkIndex = table.primaryKey.indexOf(fk.parentColumn);
      if (pkIndex < 0) continue;
      final value = primaryKey[pkIndex];
      final childPkColumns = child.primaryKey
          .map((column) => 'c."$column" AS "$column"')
          .join(', ');
      final rows = await db
          .customSelect(
            'SELECT $childPkColumns FROM "${child.name}" c '
            'WHERE c."${fk.column}" = ?',
            variables: <Variable>[Variable<Object>(value ?? '')],
          )
          .get();
      for (final row in rows) {
        final childPk = <Object?>[
          for (final column in child.primaryKey) row.data[column],
        ];
        if (fk.onDelete == 'CASCADE') {
          await deleteRow(db, schema, child.name, childPk);
          final stamp = await _nextStamp();
          await _setMark(
            child.name,
            encodePk(childPk),
            stamp: stamp,
            dirty: true,
          );
          changed.add(child.name);
        } else {
          final current = await readRow(db, schema, child.name, childPk);
          if (current == null || current[fk.column] == null) continue;
          current[fk.column] = null;
          await writeRow(db, schema, child.name, current);
          final stamp = await _nextStamp();
          await _setMark(
            child.name,
            encodePk(childPk),
            stamp: stamp,
            dirty: true,
          );
          changed.add(child.name);
        }
      }
    }
    await deleteRow(db, schema, table.name, primaryKey);
    changed.add(table.name);
    return changed;
  }

  /// Delete children whose parent is gone, and clear references that may not
  /// dangle. Each change is marked as this device's own.
  Future<Set<String>> _repairOrphans(SyncSchema schema) async {
    final changed = <String>{};
    for (final parent in schema.tables) {
      for (final fk in parent.referencedBy) {
        final child = schema[fk.child];
        if (child == null) continue;
        final childPkColumns = child.primaryKey
            .map((column) => 'c."$column" AS "$column"')
            .join(', ');
        final rows = await db
            .customSelect(
              'SELECT $childPkColumns FROM "${child.name}" c '
              'WHERE c."${fk.column}" IS NOT NULL AND NOT EXISTS ('
              'SELECT 1 FROM "${parent.name}" p '
              'WHERE p."${fk.parentColumn}" = c."${fk.column}")',
            )
            .get();
        for (final row in rows) {
          final childPk = <Object?>[
            for (final column in child.primaryKey) row.data[column],
          ];
          if (fk.onDelete == 'CASCADE') {
            await deleteRow(db, schema, child.name, childPk);
          } else {
            final current = await readRow(db, schema, child.name, childPk);
            if (current == null) continue;
            current[fk.column] = null;
            await writeRow(db, schema, child.name, current);
          }
          final stamp = await _nextStamp();
          await _setMark(
            child.name,
            encodePk(childPk),
            stamp: stamp,
            dirty: true,
          );
          changed.add(child.name);
        }
      }
    }
    return changed;
  }

  // -------------------------------------------------------------------
  // Push

  Future<List<SyncMark>> _dirtyMarks() async {
    final rows =
        await (db.select(db.syncMarks)
              ..where((m) => m.dirty.equals(true))
              ..orderBy([(m) => OrderingTerm(expression: m.stamp)]))
            .get();
    return rows;
  }

  /// Push dirty marks in batches of at most 200 rows or 1 MB. A mark is
  /// cleaned only when its stamp is still the one sent.
  Future<int> push() async {
    final schema = await _schema;
    var sentTotal = 0;
    final tried = <String>{};
    while (true) {
      final marks = await _dirtyMarks();
      if (marks.isEmpty) break;
      final batch = <(SyncMark, SealedRow)>[];
      var size = 0;
      var cleaned = 0;
      for (final mark in marks) {
        if (mark.tbl == 'settings' && isDeviceOnlyMark(mark.tbl, mark.pk)) {
          await _deleteMark(mark.tbl, mark.pk);
          continue;
        }
        final table = schema[mark.tbl];
        if (table == null) {
          await _deleteMark(mark.tbl, mark.pk);
          continue;
        }
        final pk = decodePk(mark.pk);
        if (pk.length != table.primaryKey.length) {
          await _deleteMark(mark.tbl, mark.pk);
          continue;
        }
        final key = '${mark.tbl}\u0000${mark.pk}\u0000${mark.stamp}';
        if (tried.contains(key)) {
          // The same version was already sent in this pass and kept its
          // dirty flag (the user changed it again). Leave it for the next
          // run.
          continue;
        }
        if (batch.length >= 200) break;
        final row = await readRow(db, schema, mark.tbl, pk);
        final text = buildRowText(table: mark.tbl, primaryKey: pk, data: row);
        final hash = hashText(text);
        if (mark.sent == hash) {
          final changed = await _cleanMark(mark.tbl, mark.pk, mark.stamp, hash);
          if (changed) cleaned++;
          continue;
        }
        final sealed = await sealRow(
          keys: _keys,
          userId: _userId,
          epoch: _epoch,
          table: mark.tbl,
          primaryKey: pk,
          data: row,
          stamp: mark.stamp,
        );
        if (batch.isNotEmpty && size + sealed.body.length > 1024 * 1024) {
          break;
        }
        tried.add(key);
        batch.add((mark, sealed));
        size += sealed.body.length;
        if (marks.isNotEmpty && batch.length % 32 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
      if (batch.isEmpty) {
        if (cleaned > 0) continue;
        break;
      }
      final result = await _withHello(
        () => api.push(_epoch, <OnlinePushedRow>[
          for (final item in batch)
            OnlinePushedRow(
              k: item.$2.k,
              stamp: item.$2.stamp,
              body: item.$2.body,
            ),
        ]),
      );
      await _learnClock(result.now);
      for (final item in batch) {
        await _cleanMark(
          item.$1.tbl,
          item.$1.pk,
          item.$1.stamp,
          item.$2.textHash,
        );
      }
      sentTotal += batch.length;
      await Future<void>.delayed(Duration.zero);
    }
    if (sentTotal > 0) await _refreshWaiting();
    return sentTotal;
  }

  Future<bool> _cleanMark(String tbl, String pk, int stamp, String hash) async {
    final changed = await db.customUpdate(
      'UPDATE sync_marks SET dirty = 0, sent = ? '
      'WHERE tbl = ? AND pk = ? AND stamp = ?',
      variables: <Variable>[
        Variable<String>(hash),
        Variable<String>(tbl),
        Variable<String>(pk),
        Variable<int>(stamp),
      ],
      updates: {db.syncMarks},
    );
    return changed > 0;
  }

  // -------------------------------------------------------------------
  // First upload and a new passphrase

  /// Make a new copy: lock everything with [passphrase] and replace whatever
  /// is online. Progress goes from 0 to 1.
  Future<void> uploadFirstCopy(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    final schema = await _schema;
    _moving = true;
    _move = OnlineMove.firstUpload;
    _progress = 0;
    onProgress(0);
    await _emit();
    try {
      await enableFollowing();
      final state = await _remoteState();
      await _learnClock(state.now);
      final oldHead = state.copy?.head ?? 0;

      final salt = secureBytes(kOnlineSaltLength);
      final info = KdfInfo(rounds: kOnlineKdfDefaultRounds, salt: salt);
      final kek = await deriveKek(
        passphrase: passphrase,
        salt: salt,
        rounds: info.rounds,
        kdf: _kdf,
      );
      final dataKey = secureBytes(kOnlineKeyLength);
      final wrapped = await wrapDataKey(
        kek: kek,
        dataKey: dataKey,
        userId: _userId,
      );
      final newKeys = await OnlineKeys.fromDataKey(dataKey);
      final newEpoch = await api.beginEpoch(info, wrapped);

      final uploaded = await _uploadAll(
        schema,
        newEpoch,
        newKeys,
        onProgress: onProgress,
      );

      var seen = oldHead;
      for (var attempt = 0; attempt < 5; attempt++) {
        try {
          final committed = await _withHello(
            () => api.commitEpoch(newEpoch, seen),
          );
          _epoch = newEpoch;
          _keys = newKeys;
          await _cleanUploaded(uploaded);
          await db.transaction(() async {
            await _setApplying(true);
            await _setCursor(newEpoch, committed.copy?.head ?? 0);
            await _setApplying(false);
          });
          onProgress(1);
          _progress = 1;
          break;
        } on OnlineBehindException {
          final latest = await _remoteState();
          seen = latest.copy?.head ?? seen;
        }
      }
      _lastProblem = null;
      _lastSynced = DateTime.now().toUtc();
      await _saveLastSynced();
    } finally {
      _moving = false;
      _move = null;
      await _refreshWaiting();
      await _emit();
    }
  }

  /// Lock everything under a new passphrase. The old copy stays untouched
  /// until `commit_epoch`; if the app closes before that, the old passphrase
  /// still works and this can run again.
  Future<void> changePassphrase(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    final schema = await _schema;
    _moving = true;
    _move = OnlineMove.newPassphrase;
    _progress = 0;
    onProgress(0);
    await _emit();
    try {
      // Everything that is here and online now goes into the new copy.
      await _withHello(() async {
        await pullApply();
        await push();
      });

      final salt = secureBytes(kOnlineSaltLength);
      final info = KdfInfo(rounds: kOnlineKdfDefaultRounds, salt: salt);
      final kek = await deriveKek(
        passphrase: passphrase,
        salt: salt,
        rounds: info.rounds,
        kdf: _kdf,
      );
      final dataKey = secureBytes(kOnlineKeyLength);
      final wrapped = await wrapDataKey(
        kek: kek,
        dataKey: dataKey,
        userId: _userId,
      );
      final newKeys = await OnlineKeys.fromDataKey(dataKey);
      final newEpoch = await api.beginEpoch(info, wrapped);

      final uploaded = await _uploadAll(
        schema,
        newEpoch,
        newKeys,
        onProgress: onProgress,
      );

      var lastHead = await _readHead(schema);
      for (var attempt = 0; attempt < 20; attempt++) {
        await _withHello(() async {
          await pullApply();
          final pushed = await push();
          if (pushed > 0) lastHead = await _readHead(schema);
        });
        await _uploadChanged(schema, newEpoch, newKeys, uploaded);
        try {
          final committed = await _withHello(
            () => api.commitEpoch(newEpoch, lastHead),
          );
          _epoch = newEpoch;
          _keys = newKeys;
          await _cleanUploaded(uploaded);
          await db.transaction(() async {
            await _setApplying(true);
            await _setCursor(newEpoch, committed.copy?.head ?? 0);
            await _setApplying(false);
          });
          _lastProblem = null;
          _lastSynced = DateTime.now().toUtc();
          await _saveLastSynced();
          onProgress(1);
          _progress = 1;
          return;
        } on OnlineBehindException {
          final latest = await _remoteState();
          lastHead = latest.copy?.head ?? lastHead;
        }
      }
      throw const OnlineException(OnlineProblem.service);
    } finally {
      _moving = false;
      _move = null;
      await _refreshWaiting();
      await _emit();
    }
  }

  Future<int> _readHead(SyncSchema schema) async {
    final latest = await _remoteState();
    if (latest.copy == null || latest.copy!.epoch != _epoch) {
      throw const OnlineEpochException();
    }
    return latest.copy!.head;
  }

  /// Upload every followed row to [epoch] with the stamp it already has,
  /// remembering the text sent for each so later changes can be caught up.
  Future<Map<String, ({int stamp, String hash})>> _uploadAll(
    SyncSchema schema,
    int epoch,
    OnlineKeys keys, {
    required void Function(double) onProgress,
  }) async {
    final uploaded = <String, ({int stamp, String hash})>{};
    final work = <_UploadRow>[];

    for (final table in schema.tables) {
      final pkColumns = table.primaryKey
          .map((column) => '"$column"')
          .join(', ');
      final rows = await db
          .customSelect('SELECT $pkColumns FROM "${table.name}"')
          .get();
      for (final row in rows) {
        final pk = <Object?>[
          for (final column in table.primaryKey) row.data[column],
        ];
        final pkJson = encodePk(pk);
        if (table.isSettings &&
            isDeviceOnlySetting((pk.first as String?) ?? '')) {
          continue;
        }
        var mark = await _readMark(table.name, pkJson);
        if (mark == null) {
          final stamp = await _nextStamp();
          await _setMark(table.name, pkJson, stamp: stamp, dirty: true);
          mark = await _readMark(table.name, pkJson);
        }
        work.add(_UploadRow(table.name, pk, pkJson, mark!.stamp));
      }
      await Future<void>.delayed(Duration.zero);
    }

    final total = work.length;
    var done = 0;
    var index = 0;
    while (index < work.length) {
      final page = <_UploadRow>[];
      var size = 0;
      while (index < work.length && page.length < 200) {
        final item = work[index];
        final row = await readRow(db, schema, item.table, item.pk);
        final text = buildRowText(
          table: item.table,
          primaryKey: item.pk,
          data: row,
        );
        final hash = hashText(text);
        final sealed = await sealRow(
          keys: keys,
          userId: _userId,
          epoch: epoch,
          table: item.table,
          primaryKey: item.pk,
          data: row,
          stamp: item.stamp,
        );
        if (page.isNotEmpty && size + sealed.body.length > 1024 * 1024) {
          break;
        }
        page.add(item);
        size += sealed.body.length;
        item.sealed = sealed;
        item.hash = hash;
        index++;
      }
      await _withHello(
        () => api.push(epoch, <OnlinePushedRow>[
          for (final item in page)
            OnlinePushedRow(
              k: item.sealed!.k,
              stamp: item.stamp,
              body: item.sealed!.body,
            ),
        ]),
      );
      for (final item in page) {
        uploaded['${item.table}\u0000${item.pkJson}'] = (
          stamp: item.stamp,
          hash: item.hash!,
        );
        done++;
      }
      if (total > 0) {
        final value = done / total;
        _progress = value;
        onProgress(value);
        await _emit();
      }
      await Future<void>.delayed(Duration.zero);
    }
    return uploaded;
  }

  /// Push to [epoch] every row whose text differs from what was uploaded.
  Future<void> _uploadChanged(
    SyncSchema schema,
    int epoch,
    OnlineKeys keys,
    Map<String, ({int stamp, String hash})> uploaded,
  ) async {
    final marks = await db.select(db.syncMarks).get();
    final known = <String>{
      for (final mark in marks) '${mark.tbl}\u0000${mark.pk}',
    };
    final work = <_UploadRow>[];
    for (final mark in marks) {
      if (mark.tbl == 'settings' && isDeviceOnlyMark(mark.tbl, mark.pk)) {
        continue;
      }
      final table = schema[mark.tbl];
      if (table == null) continue;
      final pk = decodePk(mark.pk);
      if (pk.length != table.primaryKey.length) continue;
      final key = '${mark.tbl}\u0000${mark.pk}';
      final row = await readRow(db, schema, mark.tbl, pk);
      final text = buildRowText(table: mark.tbl, primaryKey: pk, data: row);
      final hash = hashText(text);
      if (uploaded[key]?.hash == hash) continue;
      final sealed = await sealRow(
        keys: keys,
        userId: _userId,
        epoch: epoch,
        table: mark.tbl,
        primaryKey: pk,
        data: row,
        stamp: mark.stamp,
      );
      work.add(
        _UploadRow(mark.tbl, pk, mark.pk, mark.stamp)
          ..sealed = sealed
          ..hash = hash,
      );
    }
    // Rows that exist but never had a mark.
    for (final table in schema.tables) {
      if (table.isSettings) continue;
      final pkColumns = table.primaryKey
          .map((column) => '"$column"')
          .join(', ');
      final rows = await db
          .customSelect('SELECT $pkColumns FROM "${table.name}"')
          .get();
      for (final row in rows) {
        final pk = <Object?>[
          for (final column in table.primaryKey) row.data[column],
        ];
        final pkJson = encodePk(pk);
        if (known.contains('${table.name}\u0000$pkJson')) continue;
        final full = await readRow(db, schema, table.name, pk);
        final hash = hashText(
          buildRowText(table: table.name, primaryKey: pk, data: full),
        );
        final stamp = await _nextStamp();
        final sealed = await sealRow(
          keys: keys,
          userId: _userId,
          epoch: epoch,
          table: table.name,
          primaryKey: pk,
          data: full,
          stamp: stamp,
        );
        work.add(
          _UploadRow(table.name, pk, pkJson, stamp)
            ..sealed = sealed
            ..hash = hash,
        );
        await _setMark(table.name, pkJson, stamp: stamp, dirty: true);
      }
    }

    var index = 0;
    while (index < work.length) {
      final page = <_UploadRow>[];
      var size = 0;
      while (index < work.length && page.length < 200) {
        final item = work[index];
        if (page.isNotEmpty && size + item.sealed!.body.length > 1024 * 1024) {
          break;
        }
        page.add(item);
        size += item.sealed!.body.length;
        index++;
      }
      await _withHello(
        () => api.push(epoch, <OnlinePushedRow>[
          for (final item in page)
            OnlinePushedRow(
              k: item.sealed!.k,
              stamp: item.stamp,
              body: item.sealed!.body,
            ),
        ]),
      );
      for (final item in page) {
        uploaded['${item.table}\u0000${item.pkJson}'] = (
          stamp: item.stamp,
          hash: item.hash!,
        );
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// After the new epoch is live, its uploads replace what the marks
  /// remembered: clean all rows whose stamp still matches what went in.
  Future<void> _cleanUploaded(
    Map<String, ({int stamp, String hash})> uploaded,
  ) async {
    for (final entry in uploaded.entries) {
      final parts = entry.key.split('\u0000');
      if (parts.length != 2) continue;
      final tbl = parts[0];
      final pk = parts[1];
      final seen = entry.value;
      await db.customUpdate(
        "UPDATE sync_marks SET dirty = 0, sent = ? "
        'WHERE tbl = ? AND pk = ? AND stamp = ?',
        variables: <Variable>[
          Variable<String>(seen.hash),
          Variable<String>(tbl),
          Variable<String>(pk),
          Variable<int>(seen.stamp),
        ],
        updates: {db.syncMarks},
      );
    }
    await _refreshWaiting();
  }

  /// Finish the upload of [prepared] that an earlier run began.
  Future<void> carryOn({required void Function(double) onProgress}) =>
      throw UnimplementedError();

  /// Fill an empty database from what [cache] kept: the server's rows up to
  /// [cursor], and this browser's own [waiting] changes. No network.
  Future<void> restore({
    required List<OnlinePullRow> rows,
    required int cursor,
    required List<OnlinePushedRow> waiting,
  }) => throw UnimplementedError();

  /// Look at the online copy as this device sees it, and work out its epoch
  /// and keys from a passphrase. Returns null when the passphrase does not
  /// fit (and throws [OnlineProblem.wrongPassphrase] for a changed copy).
  static Future<({int epoch, OnlineKeys keys})?> unlockCopy({
    required OnlineApi api,
    required String userId,
    required String passphrase,
    Kdf kdf = const Pbkdf2Kdf(),
  }) async {
    final state = await api.state();
    final copy = state.copy;
    if (copy == null) return null;
    final info = KdfInfo.parse(copy.kdf);
    final kek = await deriveKek(
      passphrase: passphrase,
      salt: info.salt,
      rounds: info.rounds,
      kdf: kdf,
    );
    final dataKey = await openWrapped(
      wrapped: copy.wrapped,
      kek: kek,
      userId: userId,
    );
    return (epoch: copy.epoch, keys: await OnlineKeys.fromDataKey(dataKey));
  }

  /// Take part in the copy that is online: mark what is here, then pull and
  /// push. With [replace], what is here is removed first, so the online copy
  /// wins; settings that belong to this device stay.
  Future<void> join({required bool replace}) async {
    if (replace) {
      final schema = await _schema;
      final deviceOnly = deviceOnlySettingKeys.toList();
      await db.transaction(() async {
        await _setApplying(true);
        await db.customStatement(
          'DELETE FROM settings WHERE key NOT LIKE ? AND key NOT IN '
          '(${List.filled(deviceOnly.length, '?').join(', ')})',
          <Object?>['online%', ...deviceOnly],
        );
        for (final table in schema.tables.reversed) {
          if (table.isSettings) continue;
          await db.customStatement('DELETE FROM "${table.name}"');
        }
        await db.customStatement('DELETE FROM sync_marks');
        await db.customStatement(
          'UPDATE sync_state SET following = 1, last_stamp = 0 WHERE id = 1',
        );
        await _setApplying(false);
      });
      _following = true;
      await _refreshWaiting();
    } else {
      await enableFollowing();
    }
    await syncNow();
  }

  /// Make a new copy from this device's data and return the engine to keep.
  static Future<OnlineSync> startNewCopy({
    required AuroraDatabase db,
    required OnlineApi api,
    required AppClock clock,
    required String userId,
    required String passphrase,
    required String deviceName,
    required bool browser,
    Kdf kdf = const Pbkdf2Kdf(),
    OnlineSyncTiming timing = const OnlineSyncTiming(),
    void Function(double)? onProgress,
  }) async {
    final placeholder = await OnlineKeys.fromDataKey(List<int>.filled(32, 1));
    final sync = OnlineSync(
      db: db,
      api: api,
      clock: clock,
      userId: userId,
      epoch: 0,
      keys: placeholder,
      deviceName: deviceName,
      browser: browser,
      kdf: kdf,
      timing: timing,
    );
    await sync.uploadFirstCopy(passphrase, onProgress: onProgress ?? (_) {});
    return sync;
  }
}

final class _UploadRow {
  _UploadRow(this.table, this.pk, this.pkJson, this.stamp);

  final String table;
  final List<Object?> pk;
  final String pkJson;
  final int stamp;
  SealedRow? sealed;
  String? hash;
}
