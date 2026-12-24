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
       _pending = prepared,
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

  /// The copy being made, from the first row sent until it is live.
  PreparedCopy? _pending;

  final String _userId;
  int _epoch;
  OnlineKeys _keys;

  int get epoch => _epoch;
  OnlineKeys get keys => _keys;
  String get userId => _userId;

  static const String _clockOffsetKey = 'online.clockOffset';
  static const String _cursorKey = 'online.cursor';
  static const String _lastSyncedKey = 'online.lastSynced';
  static const String _scannedKey = 'online.scanned';
  static const String _joiningScan = 'joining';

  /// 1 January 2020. No server clock can be right and be earlier.
  static const int _firstServerTime = 1577836800000;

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
  Timer? _waitingTimer;
  int _retryIndex = 0;
  bool _running = false;
  bool _again = false;
  Future<void>? _runFuture;
  Future<void>? _starting;
  bool _onScreen = false;
  bool _disposed = false;
  bool _sendingWaiting = false;
  bool _sendingWaitingAgain = false;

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
      // Settings that describe the sync itself must not wake every screen
      // that watches settings. lastSynced is written every 20 seconds.
      updates: key.startsWith('online.') ? null : {db.settings},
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
    var real = 0;
    var any = 0;
    for (final row in rows) {
      final tbl = row.read<String>('tbl');
      final pk = row.read<String>('pk');
      if (isDeviceOnlyMark(tbl, pk)) continue;
      any++;
      // The change log and chat can be long; they are not what a person
      // counts as changes. If they are all that is waiting, say one.
      if (tbl != 'change_logs' && tbl != 'chat_messages') real++;
    }
    _waiting = real > 0 ? real : (any > 0 ? 1 : 0);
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
    } else if (_lastProblem != null) {
      stage = OnlineStage.failing;
    } else if (_epoch == 0 || _pending != null) {
      // Nothing of the new copy is online yet.
      stage = OnlineStage.waiting;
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
  Future<void> start() {
    if (_changesSub != null) return Future<void>.value();
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    await _reload();
    final scanned = await _getSetting(_scannedKey);
    if (_following && scanned != '1') {
      await _scanFollowing(joining: scanned == _joiningScan);
    }
    if (_disposed) return;
    _changesSub = db.tableUpdates().listen((_) async {
      if (_disposed || _moving) return;
      await _refreshWaiting();
      _scheduleWaitingCache();
      if (_waiting > 0) _scheduleChange();
      await _emit();
    });
    if (_onScreen) _startPeriodic();
  }

  /// False when the engine was closed meanwhile. Any other fault shows in the
  /// run that follows.
  Future<bool> _started() async {
    try {
      await start();
    } catch (_) {
      // The run tries again and says so.
    }
    return !_disposed;
  }

  bool get isRunning => _running;

  /// The app opened or came back.
  Future<void> resume() async {
    if (!await _started()) return;
    await _runSync(userAsked: false);
  }

  /// The internet came back.
  Future<void> networkBack() async {
    if (!await _started()) return;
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

  /// Write the waiting changes for the browser cache 250 ms after a change.
  void _scheduleWaitingCache() {
    if (cache == null) return;
    _waitingTimer?.cancel();
    _waitingTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_sendWaitingCache());
    });
  }

  /// Seal every dirty mark as it is now and hand the list to the cache.
  /// At most one call runs at a time; a change during one queues another.
  Future<void> _sendWaitingCache() async {
    if (cache == null || _disposed) return;
    _waitingTimer?.cancel();
    _waitingTimer = null;
    if (_sendingWaiting) {
      _sendingWaitingAgain = true;
      return;
    }
    _sendingWaiting = true;
    final epoch = _epoch;
    final keys = _keys;
    try {
      final schema = await _schema;
      final marks = await db
          .customSelect('SELECT tbl, pk, stamp FROM sync_marks WHERE dirty = 1')
          .get();
      final rows = <OnlinePushedRow>[];
      for (final mark in marks) {
        final tbl = mark.read<String>('tbl');
        final pk = mark.read<String>('pk');
        if (tbl == 'settings' && isDeviceOnlyMark(tbl, pk)) continue;
        final table = schema[tbl];
        if (table == null) continue;
        final key = decodePk(pk);
        if (key.length != table.primaryKey.length) continue;
        final stamp = mark.read<int>('stamp');
        final data = await readRow(db, schema, tbl, key);
        final sealed = await sealRow(
          keys: keys,
          userId: _userId,
          epoch: epoch,
          table: tbl,
          primaryKey: key,
          data: data,
          stamp: stamp,
        );
        rows.add(OnlinePushedRow(k: sealed.k, stamp: stamp, body: sealed.body));
        await Future<void>.delayed(Duration.zero);
      }
      if (epoch == _epoch) await cache!.waiting(epoch, rows);
    } catch (_) {
      // The next change or sync writes the list again.
    } finally {
      _sendingWaiting = false;
    }
    if (_sendingWaitingAgain) {
      _sendingWaitingAgain = false;
      await _sendWaitingCache();
    }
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
    _waitingTimer?.cancel();
    _states.close();
  }

  /// Never two at once.
  Future<void> _runSync({required bool userAsked}) {
    if (_moving || _disposed) return Future<void>.value();
    if (_pending != null && !_running) return _finishPending();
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
    try {
      await start();
    } catch (_) {
      // Starting can fail for a reason that is not an online problem, such
      // as a closed database. It still has to show as a failure.
      _lastProblem = OnlineProblem.service;
      _scheduleRetry();
      await _emit();
      return;
    }
    if (_moving || _disposed) return;
    // A new copy that is not online yet goes first; see [_runSync].
    if (_epoch == 0) return;
    do {
      _again = false;
      if (_moving || _disposed) return;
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
        } else {
          _lastProblem = problem.problem;
          if (problem.problem == OnlineProblem.clock) {
            // A stamp made while the device clock was wrong would be refused
            // forever, so move the pending changes to the corrected clock.
            await _restampDirty();
          }
          _scheduleRetry();
        }
        await _emit();
        return;
      } catch (_) {
        // An unexpected error is never "In sync". Keep trying as a fault.
        _lastProblem = OnlineProblem.service;
        _scheduleRetry();
        await _emit();
        return;
      }
      if (_moving) return;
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

  Future<int> _correctedNow() async {
    final row = await db
        .customSelect('SELECT ${SyncSchema.nowMsSql} AS v')
        .getSingle();
    return row.read<int>('v');
  }

  /// Learn the difference between the server's clock and this device's, and
  /// re-stamp pending changes when the difference is a real clock error.
  Future<void> _learnClock(int serverNow) async {
    // Not a time: missing, or from before Aurora was online at all.
    if (serverNow < _firstServerTime) return;
    final deviceNow = await _deviceNowSql();
    final offset = serverNow - deviceNow;
    final stored = int.tryParse(await _getSetting(_clockOffsetKey) ?? '') ?? 0;
    if ((stored - offset).abs() < 5000) return;
    await db.transaction(() async {
      await _setApplying(true);
      await _putSetting(_clockOffsetKey, 'int', '$offset');
      await _restampDirtyInTransaction();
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
    final correctedNow = await _correctedNow();
    const fiveMinutes = 5 * 60 * 1000;
    final limit = correctedNow + fiveMinutes;
    final lastStamp = await _readStateInt('last_stamp');
    var reset = false;
    if (lastStamp > limit) {
      // The wrong clock put last_stamp far in the future. Start from the
      // highest stamp the server may have seen, not from zero.
      final clean = await db
          .customSelect(
            'SELECT COALESCE(MAX(stamp), 0) AS v FROM sync_marks '
            'WHERE dirty = 0 AND stamp <= ?',
            variables: <Variable>[Variable<int>(limit)],
          )
          .getSingle();
      final base = clean.read<int>('v');
      await db.customStatement(
        'UPDATE sync_state SET last_stamp = ? WHERE id = 1',
        <Object?>[base],
      );
      reset = true;
    }
    final rows = await db
        .customSelect('SELECT tbl, pk, stamp FROM sync_marks WHERE dirty = 1')
        .get();
    var last = await _readStateInt('last_stamp');
    for (final row in rows) {
      final tbl = row.read<String>('tbl');
      final pk = row.read<String>('pk');
      if (tbl == 'settings' && isDeviceOnlyMark(tbl, pk)) {
        await _deleteMark(tbl, pk);
        continue;
      }
      final oldStamp = row.read<int>('stamp');
      var stamp = correctedNow > last + 1 ? correctedNow : last + 1;
      if (!reset && oldStamp + 1 > stamp) stamp = oldStamp + 1;
      last = stamp;
      await db.customStatement(
        'UPDATE sync_marks SET stamp = ? WHERE tbl = ? AND pk = ?',
        <Object?>[stamp, tbl, pk],
      );
    }
    await db.customStatement(
      'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
      <Object?>[last],
    );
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
      'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent, seen) '
      'VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (tbl, pk) DO UPDATE SET stamp = excluded.stamp, '
      'dirty = excluded.dirty, '
      'sent = COALESCE(excluded.sent, sync_marks.sent), '
      'seen = MAX(sync_marks.seen, excluded.seen)',
      variables: <Variable>[
        Variable<String>(tbl),
        Variable<String>(pk),
        Variable<int>(stamp),
        Variable<int>(dirty ? 1 : 0),
        Variable<Object>(sent),
        // A clean mark is only ever set from a row that is online.
        Variable<int>(dirty ? 0 : stamp),
      ],
    );
  }

  Future<void> _deleteMark(String tbl, String pk) async {
    await db.customUpdate(
      'DELETE FROM sync_marks WHERE tbl = ? AND pk = ?',
      variables: <Variable>[Variable<String>(tbl), Variable<String>(pk)],
    );
  }

  // -------------------------------------------------------------------
  // Following

  /// Turn following on: every existing row is marked once. Rows without a
  /// mark get stamp now, or 1 when [joining], so the online copy of a row
  /// wins over a fresh default.
  Future<void> enableFollowing({bool joining = false}) async {
    final scanned = joining ? _joiningScan : '0';
    await db.transaction(() async {
      await _setApplying(true);
      await db.customStatement(
        'UPDATE sync_state SET following = 1 WHERE id = 1',
      );
      await _putSetting(_scannedKey, 'string', scanned);
      await _setApplying(false);
    });
    _following = true;
    await _scanFollowing(joining: joining);
  }

  /// Mark what changed while following was off. Runs outside one long
  /// transaction and yields between pages so a large database stays alive.
  Future<void> _scanFollowing({required bool joining}) async {
    final schema = await _schema;
    final now = await _correctedNow();
    var last = await _readStateInt('last_stamp');
    if (!joining && now > last) last = now;
    var scannedStamp = 0;
    int nextStamp() {
      if (scannedStamp == 0) {
        scannedStamp = now > last + 1 ? now : last + 1;
        last = scannedStamp;
      }
      return scannedStamp;
    }

    for (final table in schema.tables) {
      final markRows = await db
          .customSelect(
            'SELECT pk, stamp, dirty, sent FROM sync_marks WHERE tbl = ?',
            variables: <Variable>[Variable<String>(table.name)],
          )
          .get();
      final marks = <String, ({int stamp, bool dirty, String? sent})>{
        for (final row in markRows)
          row.read<String>('pk'): (
            stamp: row.read<int>('stamp'),
            dirty: row.read<int>('dirty') != 0,
            sent: row.readNullable<String>('sent'),
          ),
      };
      final columns = table.columns.map((c) => '"$c"').join(', ');
      final rawRows = await db
          .customSelect('SELECT $columns FROM "${table.name}"')
          .get();
      final rows = <String, Map<String, Object?>>{};
      final keysByPk = <String, List<Object?>>{};
      for (final raw in rawRows) {
        final data = sqlRow(table, raw.data);
        final pk = primaryKeyOf(table, data);
        if (table.isSettings &&
            pk.length == 1 &&
            pk.first is String &&
            isDeviceOnlySetting(pk.first! as String)) {
          continue;
        }
        final pkJson = encodePk(pk);
        rows[pkJson] = data;
        keysByPk[pkJson] = pk;
      }

      final rowKeys = rows.keys.toList();
      for (var start = 0; start < rowKeys.length; start += 200) {
        final end = start + 200 < rowKeys.length ? start + 200 : rowKeys.length;
        await db.transaction(() async {
          for (var i = start; i < end; i++) {
            final pkJson = rowKeys[i];
            final pk = keysByPk[pkJson]!;
            final data = rows[pkJson]!;
            final hash = hashText(
              buildRowText(table: table.name, primaryKey: pk, data: data),
            );
            final mark = marks[pkJson];
            if (mark == null) {
              final stamp = joining ? 1 : now;
              await db.customStatement(
                'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) '
                'VALUES (?, ?, ?, 1, NULL) '
                'ON CONFLICT (tbl, pk) DO NOTHING',
                <Object?>[table.name, pkJson, stamp],
              );
            } else if (joining && mark.dirty) {
              // Still waiting from an earlier try. A new stamp would let a
              // fresh default beat what is online.
              continue;
            } else if (mark.sent != hash) {
              final stamp = nextStamp();
              await db.customStatement(
                'UPDATE sync_marks SET stamp = ?, dirty = 1 '
                'WHERE tbl = ? AND pk = ? AND stamp = ?',
                <Object?>[stamp, table.name, pkJson, mark.stamp],
              );
            }
          }
          await db.customStatement(
            'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
            <Object?>[last],
          );
        });
        await Future<void>.delayed(Duration.zero);
      }

      final gone = <String>[];
      for (final pkJson in marks.keys) {
        if (!rows.containsKey(pkJson)) gone.add(pkJson);
      }
      for (var start = 0; start < gone.length; start += 200) {
        final end = start + 200 < gone.length ? start + 200 : gone.length;
        await db.transaction(() async {
          for (var i = start; i < end; i++) {
            final pkJson = gone[i];
            final mark = marks[pkJson]!;
            if (isDeviceOnlyMark(table.name, pkJson)) {
              await _deleteMark(table.name, pkJson);
              continue;
            }
            final pk = decodePk(pkJson);
            final hash = hashText(
              buildRowText(table: table.name, primaryKey: pk, data: null),
            );
            if (mark.sent == hash) continue;
            if (joining && mark.dirty) continue;
            final stamp = nextStamp();
            await db.customStatement(
              'UPDATE sync_marks SET stamp = ?, dirty = 1 '
              'WHERE tbl = ? AND pk = ? AND stamp = ?',
              <Object?>[stamp, table.name, pkJson, mark.stamp],
            );
          }
          await db.customStatement(
            'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
            <Object?>[last],
          );
        });
        await Future<void>.delayed(Duration.zero);
      }
    }

    await db.transaction(() async {
      await _setApplying(true);
      await _putSetting(_scannedKey, 'string', '1');
      await _setApplying(false);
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

  Future<Map<String, SyncMark>> _readAllMarks() async {
    final rows = await db.select(db.syncMarks).get();
    return <String, SyncMark>{
      for (final row in rows) '${row.tbl}\u0000${row.pk}': row,
    };
  }

  /// Read every page after the cursor, open and sort the rows first, then
  /// write them in one short transaction.
  Future<OnlinePullOutcome> pullApply() async {
    final schema = await _schema;
    final state = await _remoteState();
    await _learnClock(state.now);
    final copy = state.copy;
    if (copy == null) throw const OnlineEpochException();
    if (copy.epoch != _epoch) {
      final kept = _pending;
      if (kept != null && kept.epoch == copy.epoch) {
        // Our commit answer was lost. The live epoch is the one we kept.
        _epoch = copy.epoch;
        _keys = await OnlineKeys.fromDataKey(kept.dataKey);
        await keeper?.copyLive(copy.epoch, kept.dataKey);
        _pending = null;
      } else {
        throw const OnlineEpochException();
      }
    }
    final startAfter = await _cursorFor(_epoch);
    var after = startAfter;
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

    var skipped = 0;
    final ops = <String, _Op>{};
    final openedRows = <(OnlinePullRow, String)>[];
    var highest = 0;
    var index = 0;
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
      openedRows.add((row, key));
      final previous = ops[key];
      if (previous != null && previous.opened.stamp >= opened.stamp) continue;
      ops[key] = _Op(opened: opened, position: table.position);
    }

    if (ops.isEmpty && after == startAfter) {
      return OnlinePullOutcome(
        received: rows.length,
        applied: 0,
        skipped: skipped,
        head: head,
      );
    }

    final ordered = ops.values.toList()
      ..sort((a, b) {
        final byTable = a.position.compareTo(b.position);
        if (byTable != 0) return byTable;
        return a.opened.stamp.compareTo(b.opened.stamp);
      });

    final changed = <String>{};
    final cacheRows = <OnlinePullRow>[];
    var applied = 0;

    await db.transaction(() async {
      await _setApplying(true);
      // Rows are written parents first and deleted children first, and any
      // dangling child is repaired below, so foreign keys are checked at the
      // commit instead of on each statement.
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      if (highest > 0) {
        await db.customStatement(
          'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
          <Object?>[highest],
        );
      }

      final marks = await _readAllMarks();
      cacheRows.addAll(<OnlinePullRow>[
        for (final (row, key) in openedRows)
          if (row.stamp >= (marks[key]?.seen ?? 0)) row,
      ]);
      // Every opened row was online, also one that changes nothing here.
      for (final MapEntry(:key, value: op) in ops.entries) {
        final mark = marks[key];
        if (mark == null || op.opened.stamp <= mark.seen) continue;
        await db.customStatement(
          'UPDATE sync_marks SET seen = MAX(seen, ?) WHERE tbl = ? AND pk = ?',
          <Object?>[op.opened.stamp, mark.tbl, mark.pk],
        );
      }
      final pendingRows = <String, List<List<Object?>>>{};
      for (final op in ordered) {
        if (op.opened.deleted) continue;
        final pk = encodePk(op.opened.primaryKey);
        final mark = marks['${op.opened.table}\u0000$pk'];
        if (_keepsLocal(mark, op.opened.stamp)) continue;
        (pendingRows[op.opened.table] ??= <List<Object?>>[]).add(
          op.opened.primaryKey,
        );
      }
      final localRows = <String, Map<String, Object?>>{};
      for (final entry in pendingRows.entries) {
        final found = await readRows(db, schema, entry.key, entry.value);
        for (final row in found.entries) {
          localRows['${entry.key}\u0000${row.key}'] = row.value;
        }
        await Future<void>.delayed(Duration.zero);
      }

      // Writes first, parents before children.
      for (final op in ordered) {
        if (op.opened.deleted) continue;
        final opened = op.opened;
        final table = schema[opened.table]!;
        final pk = encodePk(opened.primaryKey);
        final key = '${opened.table}\u0000$pk';
        final mark = marks[key];
        if (_keepsLocal(mark, opened.stamp)) continue;
        final local = localRows[key];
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
        if (_keepsLocal(mark, opened.stamp)) continue;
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
    if (cache != null && (cacheRows.isNotEmpty || after != startAfter)) {
      await cache!.pulled(_epoch, cacheRows, after);
    }
    await _emit();
    return OnlinePullOutcome(
      received: rows.length,
      applied: applied,
      skipped: skipped,
      head: head,
    );
  }

  /// A change waiting here wins when it is newer. Without one, the server's
  /// version is the truth, even when its stamp is older: a change made here
  /// and taken back leaves a high stamp that never went out.
  bool _keepsLocal(SyncMark? mark, int incoming) {
    if (mark == null) return false;
    // A newer version was online before, and the server never goes back by
    // itself.
    if (incoming < mark.seen) return true;
    if (mark.dirty) return mark.stamp >= incoming;
    return mark.stamp == incoming;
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
      // The server may accept this even if we never hear the answer.
      for (final item in batch) {
        await _clearSent(item.$1.tbl, item.$1.pk);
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
        await _recordSent(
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
    await _sendWaitingCache();
    return sentTotal;
  }

  /// Forget what was sent before a push: it may have reached the server.
  Future<void> _clearSent(String tbl, String pk) async {
    await db.customUpdate(
      'UPDATE sync_marks SET sent = NULL WHERE tbl = ? AND pk = ?',
      variables: <Variable>[Variable<String>(tbl), Variable<String>(pk)],
    );
  }

  /// The answer arrived, so this text is online. Only dirty depends on the
  /// stamp still being the one sent.
  Future<void> _recordSent(
    String tbl,
    String pk,
    int stamp,
    String hash,
  ) async {
    await db.customUpdate(
      'UPDATE sync_marks SET sent = ?, seen = MAX(seen, ?), '
      'dirty = CASE WHEN stamp = ? THEN 0 ELSE dirty END '
      'WHERE tbl = ? AND pk = ?',
      variables: <Variable>[
        Variable<String>(hash),
        Variable<int>(stamp),
        Variable<int>(stamp),
        Variable<String>(tbl),
        Variable<String>(pk),
      ],
    );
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
    );
    return changed > 0;
  }

  // -------------------------------------------------------------------
  // First upload and a new passphrase

  /// Run a move without overlapping a sync. A second move at the same time
  /// is a service error.
  Future<void> _withMove({
    required OnlineMove move,
    required void Function(double) onProgress,
    required Future<void> Function() body,
  }) async {
    if (_moving) throw const OnlineException(OnlineProblem.service);
    _moving = true;
    _move = move;
    _progress = 0;
    onProgress(0);
    await _emit();
    final running = _runFuture;
    if (running != null) await running;
    try {
      await body();
    } finally {
      _moving = false;
      _move = null;
      if (!_disposed) {
        await _refreshWaiting();
        await _emit();
        _scheduleChange();
      }
    }
  }

  Future<PreparedCopy> _newPreparedCopy(
    OnlineMove move,
    String passphrase,
  ) async {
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
    return PreparedCopy(
      move: move,
      kdf: info,
      wrapped: wrapped,
      dataKey: dataKey,
    );
  }

  /// Commit [epoch] at [seen]. When the answer is lost, or the epoch is
  /// already live on a repeated commit, ask the server what is live and
  /// treat it as committed when it is ours.
  Future<void> _commitEpoch(int epoch, int seen) async {
    try {
      await _withHello(() => api.commitEpoch(epoch, seen));
    } on OnlineBehindException {
      rethrow;
    } on OnlineEpochException {
      final state = await _remoteState();
      if (state.copy?.epoch == epoch) return;
      rethrow;
    } on OnlineException catch (error) {
      if (error.problem != OnlineProblem.offline &&
          error.problem != OnlineProblem.service) {
        rethrow;
      }
      try {
        final state = await _remoteState();
        if (state.copy?.epoch == epoch) return;
      } catch (_) {
        // Fall through to the original error.
      }
      rethrow;
    }
  }

  Future<void> _keepPending(PreparedCopy copy) async {
    _checkOpen();
    await keeper?.copyPrepared(copy);
    _pending = copy;
  }

  /// A closed engine must not go on with a move, least of all commit it.
  void _checkOpen() {
    if (_disposed) throw const OnlineException(OnlineProblem.service);
  }

  /// Finish a move that failed half way, with the same waiting times as a
  /// sync that failed.
  Future<void> _finishPending() async {
    try {
      await carryOn(onProgress: (_) {});
      _lastProblem = null;
      _retryIndex = 0;
      _retryTimer?.cancel();
      _retryTimer = null;
    } on OnlineEpochException {
      if (_pending?.move == OnlineMove.newPassphrase) {
        // Another device made a newer copy. This one has to be unlocked.
        _signedOut = true;
        _lastProblem = null;
      } else {
        _lastProblem = OnlineProblem.service;
        _scheduleRetry();
      }
    } on OnlineException catch (problem) {
      if (problem.problem == OnlineProblem.signedOut) {
        _signedOut = true;
        _lastProblem = null;
      } else {
        _lastProblem = problem.problem;
        _scheduleRetry();
      }
    } catch (_) {
      _lastProblem = OnlineProblem.service;
      _scheduleRetry();
    }
    await _emit();
  }

  Future<int> _headOrZero() async {
    final latest = await _remoteState();
    return latest.copy?.head ?? 0;
  }

  Future<void> _takeOver({
    required int epoch,
    required OnlineKeys keys,
    required List<int> dataKey,
    required Map<String, ({int stamp, String hash})> uploaded,
  }) async {
    _epoch = epoch;
    _keys = keys;
    await _cleanUploaded(uploaded);
    await db.transaction(() async {
      await _setApplying(true);
      // From the start: another device may have written since, and a browser
      // keeps the rows it reads.
      await _setCursor(epoch, 0);
      await _setApplying(false);
    });
    await keeper?.copyLive(epoch, dataKey);
    _pending = null;
    _lastProblem = null;
    _lastSynced = clock.now().toUtc();
    await _saveLastSynced();
    await _refreshWaiting();
    await _sendWaitingCache();
  }

  /// Upload everything to a new epoch and commit it. Both kinds of move
  /// share this, with a catch-up round for a changed passphrase.
  Future<void> _uploadAndCommit({
    required SyncSchema schema,
    required PreparedCopy base,
    required bool catchUp,
    required void Function(double) onProgress,
  }) async {
    final dataKey = base.dataKey;
    final newKeys = await OnlineKeys.fromDataKey(dataKey);
    if (catchUp) {
      await _withHello(() async {
        await pullApply();
        await push();
      });
    }
    // Kept before the first row goes out, without an epoch yet.
    await _keepPending(base);
    final newEpoch = await api.beginEpoch(base.kdf, base.wrapped);
    final copy = base.withEpoch(newEpoch);
    final uploaded = await _uploadAll(
      schema,
      newEpoch,
      newKeys,
      onProgress: onProgress,
    );
    var head = catchUp ? await _readHead(schema) : await _headOrZero();
    final attempts = catchUp ? 20 : 5;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (catchUp) {
        await _withHello(() async {
          await pullApply();
          final pushed = await push();
          if (pushed > 0) head = await _readHead(schema);
        });
        await _uploadChanged(schema, newEpoch, newKeys, uploaded);
      }
      // The epoch is known now; keep it before asking to commit.
      await _keepPending(copy);
      try {
        await _commitEpoch(newEpoch, head);
        await _takeOver(
          epoch: newEpoch,
          keys: newKeys,
          dataKey: dataKey,
          uploaded: uploaded,
        );
        _progress = 1;
        onProgress(1);
        return;
      } on OnlineBehindException {
        final latest = await _remoteState();
        head = latest.copy?.head ?? head;
      }
    }
    throw const OnlineException(OnlineProblem.service);
  }

  /// Make a new copy: lock everything with [passphrase] and replace whatever
  /// is online. Progress goes from 0 to 1.
  Future<void> uploadFirstCopy(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    await _withMove(
      move: OnlineMove.firstUpload,
      onProgress: onProgress,
      body: () async {
        final schema = await _schema;
        await enableFollowing();
        final base = await _newPreparedCopy(OnlineMove.firstUpload, passphrase);
        // Kept first: without internet the upload goes on later by itself.
        await _keepPending(base);
        final state = await _remoteState();
        await _learnClock(state.now);
        await _uploadAndCommit(
          schema: schema,
          base: base,
          catchUp: false,
          onProgress: onProgress,
        );
      },
    );
  }

  /// Lock everything under a new passphrase. The old copy stays untouched
  /// until `commit_epoch`; if the app closes before that, the old passphrase
  /// still works and this can run again.
  Future<void> changePassphrase(
    String passphrase, {
    required void Function(double) onProgress,
  }) async {
    await _withMove(
      move: OnlineMove.newPassphrase,
      onProgress: onProgress,
      body: () async {
        final schema = await _schema;
        final base = await _newPreparedCopy(
          OnlineMove.newPassphrase,
          passphrase,
        );
        await _uploadAndCommit(
          schema: schema,
          base: base,
          catchUp: true,
          onProgress: onProgress,
        );
      },
    );
  }

  Future<int> _readHead(SyncSchema schema) async {
    final latest = await _remoteState();
    if (latest.copy == null || latest.copy!.epoch != _epoch) {
      throw const OnlineEpochException();
    }
    return latest.copy!.head;
  }

  // Rows sent to a copy that is not live yet leave the marks alone: the marks
  // speak about the live copy until the commit, see [_cleanUploaded].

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

    final markRows = await db.select(db.syncMarks).get();
    final marks = <String, SyncMark>{
      for (final mark in markRows) '${mark.tbl}\u0000${mark.pk}': mark,
    };
    final now = await _correctedNow();
    var last = await _readStateInt('last_stamp');
    int nextStamp() {
      final stamp = now > last + 1 ? now : last + 1;
      last = stamp;
      return stamp;
    }

    var addedMarks = false;
    for (final table in schema.tables) {
      final columns = table.columns.map((c) => '"$c"').join(', ');
      final rows = await db
          .customSelect('SELECT $columns FROM "${table.name}"')
          .get();
      for (final raw in rows) {
        final data = sqlRow(table, raw.data);
        final pk = primaryKeyOf(table, data);
        if (table.isSettings &&
            pk.length == 1 &&
            pk.first is String &&
            isDeviceOnlySetting(pk.first! as String)) {
          continue;
        }
        final pkJson = encodePk(pk);
        final key = '${table.name}\u0000$pkJson';
        final mark = marks[key];
        int stamp;
        if (mark == null) {
          stamp = nextStamp();
          addedMarks = true;
          await db.customStatement(
            'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) '
            'VALUES (?, ?, ?, 1, NULL) '
            'ON CONFLICT (tbl, pk) DO NOTHING',
            <Object?>[table.name, pkJson, stamp],
          );
        } else {
          stamp = mark.stamp;
        }
        work.add(_UploadRow(table.name, pk, pkJson, stamp));
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (addedMarks) {
      // A trigger may have made a mark between the read and the insert.
      final fresh = await db.select(db.syncMarks).get();
      final byKey = <String, SyncMark>{
        for (final mark in fresh) '${mark.tbl}\u0000${mark.pk}': mark,
      };
      for (final item in work) {
        final mark = byKey['${item.table}\u0000${item.pkJson}'];
        if (mark != null) item.stamp = mark.stamp;
      }
      await db.customStatement(
        'UPDATE sync_state SET last_stamp = MAX(last_stamp, ?) WHERE id = 1',
        <Object?>[last],
      );
    }

    final total = work.length;
    var done = 0;
    var index = 0;
    while (index < work.length) {
      _checkOpen();
      final pageEnd = index + 200 > work.length ? work.length : index + 200;
      final slice = work.sublist(index, pageEnd);
      final byTable = <String, List<List<Object?>>>{};
      for (final item in slice) {
        (byTable[item.table] ??= <List<Object?>>[]).add(item.pk);
      }
      final dataByKey = <String, Map<String, Object?>>{};
      for (final entry in byTable.entries) {
        final found = await readRows(db, schema, entry.key, entry.value);
        for (final row in found.entries) {
          dataByKey['${entry.key}\u0000${row.key}'] = row.value;
        }
      }
      final page = <_UploadRow>[];
      var size = 0;
      for (final item in slice) {
        final data = dataByKey['${item.table}\u0000${item.pkJson}'];
        final text = buildRowText(
          table: item.table,
          primaryKey: item.pk,
          data: data,
        );
        final hash = hashText(text);
        final sealed = await sealRow(
          keys: keys,
          userId: _userId,
          epoch: epoch,
          table: item.table,
          primaryKey: item.pk,
          data: data,
          stamp: item.stamp,
        );
        if (page.isNotEmpty && size + sealed.body.length > 1024 * 1024) {
          break;
        }
        item
          ..sealed = sealed
          ..hash = hash;
        page.add(item);
        size += sealed.body.length;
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
    final rowsByKey = <String, Map<String, Object?>>{};
    for (final table in schema.tables) {
      final columns = table.columns.map((c) => '"$c"').join(', ');
      final rawRows = await db
          .customSelect('SELECT $columns FROM "${table.name}"')
          .get();
      for (final raw in rawRows) {
        final data = sqlRow(table, raw.data);
        rowsByKey['${table.name}\u0000${encodePk(primaryKeyOf(table, data))}'] =
            data;
      }
      await Future<void>.delayed(Duration.zero);
    }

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
      final data = rowsByKey[key];
      final text = buildRowText(table: mark.tbl, primaryKey: pk, data: data);
      final hash = hashText(text);
      if (uploaded[key]?.hash == hash) {
        uploaded[key] = (stamp: mark.stamp, hash: hash);
        continue;
      }
      final sealed = await sealRow(
        keys: keys,
        userId: _userId,
        epoch: epoch,
        table: mark.tbl,
        primaryKey: pk,
        data: data,
        stamp: mark.stamp,
      );
      work.add(
        _UploadRow(mark.tbl, pk, mark.pk, mark.stamp)
          ..sealed = sealed
          ..hash = hash,
      );
      await Future<void>.delayed(Duration.zero);
    }
    // Rows that exist but never had a mark.
    for (final entry in rowsByKey.entries) {
      if (known.contains(entry.key)) continue;
      final parts = entry.key.split('\u0000');
      if (parts.length != 2) continue;
      final tableName = parts[0];
      final pkJson = parts[1];
      final table = schema[tableName];
      if (table == null) continue;
      if (table.isSettings && isDeviceOnlyMark(tableName, pkJson)) continue;
      final data = entry.value;
      final pk = decodePk(pkJson);
      final hash = hashText(
        buildRowText(table: tableName, primaryKey: pk, data: data),
      );
      final stamp = await _nextStamp();
      final sealed = await sealRow(
        keys: keys,
        userId: _userId,
        epoch: epoch,
        table: tableName,
        primaryKey: pk,
        data: data,
        stamp: stamp,
      );
      work.add(
        _UploadRow(tableName, pk, pkJson, stamp)
          ..sealed = sealed
          ..hash = hash,
      );
      await _setMark(tableName, pkJson, stamp: stamp, dirty: true);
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
  /// remembered: sent gets the hash that went out, and dirty clears only
  /// when the stamp is still the one sent.
  Future<void> _cleanUploaded(
    Map<String, ({int stamp, String hash})> uploaded,
  ) async {
    final entries = uploaded.entries.toList();
    for (var start = 0; start < entries.length; start += 500) {
      final end = start + 500 < entries.length ? start + 500 : entries.length;
      await db.transaction(() async {
        for (var i = start; i < end; i++) {
          final parts = entries[i].key.split('\u0000');
          if (parts.length != 2) continue;
          final seen = entries[i].value;
          await _recordSent(parts[0], parts[1], seen.stamp, seen.hash);
        }
      });
      await Future<void>.delayed(Duration.zero);
    }
    await _refreshWaiting();
  }

  /// Finish the upload of [prepared] that an earlier run began.
  Future<void> carryOn({required void Function(double) onProgress}) async {
    final kept = _pending;
    if (kept == null) return;
    await _withMove(
      move: kept.move,
      onProgress: onProgress,
      body: () async {
        final schema = await _schema;
        final state = await _remoteState();
        final live = state.copy;
        if (kept.epoch != null && live != null && live.epoch == kept.epoch) {
          // The commit happened, even if its answer did not arrive.
          final dataKey = kept.dataKey;
          _epoch = kept.epoch!;
          _keys = await OnlineKeys.fromDataKey(dataKey);
          await db.transaction(() async {
            await _setApplying(true);
            await _setCursor(_epoch, 0);
            await _setApplying(false);
          });
          await keeper?.copyLive(_epoch, dataKey);
          _pending = null;
          _lastProblem = null;
          _lastSynced = clock.now().toUtc();
          await _saveLastSynced();
          _progress = 1;
          onProgress(1);
          await _refreshWaiting();
          await _sendWaitingCache();
          return;
        }
        final base = PreparedCopy(
          move: kept.move,
          kdf: kept.kdf,
          wrapped: kept.wrapped,
          dataKey: kept.dataKey,
        );
        await _uploadAndCommit(
          schema: schema,
          base: base,
          catchUp: kept.move == OnlineMove.newPassphrase,
          onProgress: onProgress,
        );
      },
    );
  }

  /// Fill an empty database from what [cache] kept: the server's rows up to
  /// [cursor], and this browser's own [waiting] changes. No network.
  Future<void> restore({
    required List<OnlinePullRow> rows,
    required int cursor,
    required List<OnlinePushedRow> waiting,
    void Function(double)? onProgress,
  }) async {
    final schema = await _schema;
    onProgress?.call(0);
    final total = rows.length + waiting.length;
    var processed = 0;

    final kept = <String, OpenedRow>{};
    for (final row in rows) {
      final opened = await openRow(
        keys: _keys,
        userId: _userId,
        epoch: _epoch,
        k: row.k,
        stamp: row.stamp,
        body: row.body,
      );
      processed++;
      if (opened != null) {
        final table = schema[opened.table];
        if (table != null &&
            opened.primaryKey.length == table.primaryKey.length) {
          final key = '${opened.table}\u0000${encodePk(opened.primaryKey)}';
          final previous = kept[key];
          if (previous == null || previous.stamp < opened.stamp) {
            kept[key] = opened;
          }
        }
      }
      if (processed % 32 == 0) {
        await Future<void>.delayed(Duration.zero);
        if (total > 0) onProgress?.call(processed / total);
      }
    }

    final waitingRows = <String, OpenedRow>{};
    for (final row in waiting) {
      final opened = await openRow(
        keys: _keys,
        userId: _userId,
        epoch: _epoch,
        k: row.k,
        stamp: row.stamp,
        body: row.body,
      );
      processed++;
      if (opened != null) {
        final table = schema[opened.table];
        if (table != null &&
            opened.primaryKey.length == table.primaryKey.length) {
          final key = '${opened.table}\u0000${encodePk(opened.primaryKey)}';
          final previous = waitingRows[key];
          if (previous == null || previous.stamp < opened.stamp) {
            waitingRows[key] = opened;
          }
        }
      }
      if (processed % 32 == 0) {
        await Future<void>.delayed(Duration.zero);
        if (total > 0) onProgress?.call(processed / total);
      }
    }

    final keptOrdered = kept.values.toList()
      ..sort((a, b) {
        final byTable = schema[a.table]!.position.compareTo(
          schema[b.table]!.position,
        );
        if (byTable != 0) return byTable;
        return a.stamp.compareTo(b.stamp);
      });
    final writes = keptOrdered.where((row) => !row.deleted).toList();
    final deletes = keptOrdered
        .where((row) => row.deleted)
        .toList()
        .reversed
        .toList();

    var highest = 0;
    final seenStamps = <String, int>{};
    // A new database starts with built-in rows. They are not what was kept.
    await db.transaction(() async {
      await _setApplying(true);
      await _wipe(schema);
    });
    // A child can arrive in an earlier page than its parent, or without one.
    // Checked once at the end instead.
    await db.customStatement('PRAGMA foreign_keys = OFF');

    Future<void> writeRestored(List<OpenedRow> list) async {
      for (var start = 0; start < list.length; start += 200) {
        final end = start + 200 < list.length ? start + 200 : list.length;
        await db.transaction(() async {
          await db.customStatement('PRAGMA defer_foreign_keys = ON');
          for (var i = start; i < end; i++) {
            final opened = list[i];
            final table = schema[opened.table]!;
            final pk = encodePk(opened.primaryKey);
            final row = <String, Object?>{
              for (var j = 0; j < table.primaryKey.length; j++)
                table.primaryKey[j]: opened.primaryKey[j],
              ...?opened.data,
            };
            await writeRow(db, schema, opened.table, row);
            await _setMark(
              opened.table,
              pk,
              stamp: opened.stamp,
              dirty: false,
              sent: opened.textHash,
            );
            seenStamps['${opened.table}\u0000$pk'] = opened.stamp;
            if (opened.stamp > highest) highest = opened.stamp;
          }
        });
        await Future<void>.delayed(Duration.zero);
      }
    }

    await writeRestored(writes);

    for (var start = 0; start < deletes.length; start += 200) {
      final end = start + 200 < deletes.length ? start + 200 : deletes.length;
      await db.transaction(() async {
        await db.customStatement('PRAGMA defer_foreign_keys = ON');
        for (var i = start; i < end; i++) {
          final opened = deletes[i];
          final pk = encodePk(opened.primaryKey);
          await deleteRow(db, schema, opened.table, opened.primaryKey);
          await _setMark(
            opened.table,
            pk,
            stamp: opened.stamp,
            dirty: false,
            sent: opened.textHash,
          );
          seenStamps['${opened.table}\u0000$pk'] = opened.stamp;
          if (opened.stamp > highest) highest = opened.stamp;
        }
      });
      await Future<void>.delayed(Duration.zero);
    }

    final waitingOrdered = waitingRows.values.toList()
      ..sort((a, b) {
        final byTable = schema[a.table]!.position.compareTo(
          schema[b.table]!.position,
        );
        if (byTable != 0) return byTable;
        return a.stamp.compareTo(b.stamp);
      });
    for (var start = 0; start < waitingOrdered.length; start += 200) {
      final end = start + 200 < waitingOrdered.length
          ? start + 200
          : waitingOrdered.length;
      await db.transaction(() async {
        await db.customStatement('PRAGMA defer_foreign_keys = ON');
        for (var i = start; i < end; i++) {
          final opened = waitingOrdered[i];
          final table = schema[opened.table]!;
          final pk = encodePk(opened.primaryKey);
          final key = '${opened.table}\u0000$pk';
          final knownStamp = seenStamps[key];
          if (knownStamp != null && knownStamp > opened.stamp) continue;
          if (opened.deleted) {
            await deleteRow(db, schema, opened.table, opened.primaryKey);
          } else {
            final row = <String, Object?>{
              for (var j = 0; j < table.primaryKey.length; j++)
                table.primaryKey[j]: opened.primaryKey[j],
              ...?opened.data,
            };
            await writeRow(db, schema, opened.table, row);
          }
          await _setMark(opened.table, pk, stamp: opened.stamp, dirty: true);
          seenStamps[key] = opened.stamp;
          if (opened.stamp > highest) highest = opened.stamp;
        }
      });
      await Future<void>.delayed(Duration.zero);
    }

    await db.transaction(() async {
      await _setApplying(true);
      await _setCursor(_epoch, cursor);
      await db.customStatement(
        'UPDATE sync_state SET following = 1, '
        'last_stamp = MAX(last_stamp, ?) WHERE id = 1',
        <Object?>[highest],
      );
      await _repairOrphans(schema);
      await _putSetting(_scannedKey, 'string', '1');
      await _setApplying(false);
    });
    await db.customStatement('PRAGMA foreign_keys = ON');
    _following = true;
    db.markTablesUpdated([for (final table in schema.tables) table.info]);
    await _refreshWaiting();
    onProgress?.call(1);
    await _emit();
  }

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

  /// Remove everything that travels. Settings of this device stay.
  Future<void> _wipe(SyncSchema schema) async {
    final deviceOnly = deviceOnlySettingKeys.toList();
    await db.customStatement('PRAGMA defer_foreign_keys = ON');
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
  }

  /// Take part in the copy that is online: mark what is here, then pull and
  /// push. With [replace], what is here is removed first, so the online copy
  /// wins; settings that belong to this device stay.
  Future<void> join({required bool replace}) async {
    if (replace) {
      final schema = await _schema;
      await db.transaction(() async {
        await _setApplying(true);
        await _wipe(schema);
        // Everything has to come again, also when this was tried before.
        await _setCursor(_epoch, 0);
        await db.customStatement(
          'UPDATE sync_state SET following = 1, last_stamp = 0 WHERE id = 1',
        );
        await _putSetting(_scannedKey, 'string', '1');
        await _setApplying(false);
      });
      _following = true;
      db.markTablesUpdated([for (final table in schema.tables) table.info]);
      await _refreshWaiting();
    } else {
      await enableFollowing(joining: true);
      final seen = (await _getSetting(_cursorKey))?.split(':').first;
      if (seen != '$_epoch') {
        // What the marks remember is about another copy. Offer every row
        // with the stamp it has; the server keeps the newer ones.
        await db.customStatement(
          'UPDATE sync_marks SET dirty = 1, sent = NULL, seen = 0',
        );
      }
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
  int stamp;
  SealedRow? sealed;
  String? hash;
}
