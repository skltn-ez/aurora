/// Aurora online in a browser: the gates, the kept rows and the sync engine.
///
/// One instance lives for the whole page. It reads the vault, opens the
/// right gate, keeps the database in memory, and hands the laptop shell a
/// [BrowserSession] once the copy is open.
library;

import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../../web_app/session.dart';
import '../core/api.dart';
import '../core/crypto.dart';
import '../core/rows.dart';
import '../core/sync.dart';
import '../online_ports.dart';
import 'browser_session.dart';
import 'browser_vault.dart';
import 'cache_restore.dart';
import 'online_browser_extra.dart';
import 'online_link.dart';
import 'tab_lock.dart';

final class PageOnlineBrowser implements OnlineBrowser, OnlineTabsBrowser {
  PageOnlineBrowser({
    required this.baseUrl,
    required this.publicKey,
    required this.client,
    required this.vault,
    required this.openDatabase,
    required this.clock,
    required this.deviceName,
    required this.redirectUrl,
    IncomingLink incomingLink = IncomingLink.none,
    TabLock? tabLock,
    Kdf kdf = const Pbkdf2Kdf(),
    OnlineSyncTiming timing = const OnlineSyncTiming(),
    DateTime Function()? now,
    this.apiTimeout = const Duration(seconds: 20),
  }) : _incoming = incomingLink,
       _tabLock = tabLock,
       _kdf = kdf,
       _timing = timing,
       _now = now ?? DateTime.now;

  final String baseUrl;
  final String publicKey;
  final http.Client client;
  final BrowserVault vault;
  final Future<AuroraDatabase> Function() openDatabase;
  final AppClock clock;
  final String deviceName;
  final String redirectUrl;
  final Duration apiTimeout;

  final IncomingLink _incoming;
  final TabLock? _tabLock;
  final Kdf _kdf;
  final OnlineSyncTiming _timing;
  final DateTime Function() _now;

  late final OnlineApi _api = OnlineApi(
    baseUrl: baseUrl,
    publicKey: publicKey,
    client: client,
    tokens: vault,
    now: _now,
    timeout: apiTimeout,
  );

  OnlineBrowserState _state = const OnlineBrowserState(OnlineGate.opening);
  final StreamController<OnlineBrowserState> _states =
      StreamController<OnlineBrowserState>.broadcast();
  final StreamController<void> _tabChanges = StreamController<void>.broadcast();
  StreamSubscription<OnlineState>? _syncSub;
  _OpenCopy? _copy;
  TabLease? _lease;
  OnlineTokens? _linkTokens;
  bool _started = false;
  bool _isOpen = false;
  bool _onScreen = true;
  bool _heldByAnotherTab = false;
  bool _disposed = false;
  bool _mirroring = false;
  bool _mirrorAgain = false;
  String? _mirrorKey;
  int? _epoch;

  @override
  OnlineBrowserState get state => _state;

  @override
  Stream<OnlineBrowserState> watch() async* {
    yield _state;
    yield* _states.stream;
  }

  @override
  bool get heldByAnotherTab => _heldByAnotherTab;

  @override
  Stream<void> get tabChanges => _tabChanges.stream;

  // -------------------------------------------------------------------
  // Start

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _emit(const OnlineBrowserState(OnlineGate.opening));

    switch (_incoming.kind) {
      case IncomingLinkKind.emailConfirmed:
        unawaited(_revokeIncomingTokens());
        _emit(const OnlineBrowserState(OnlineGate.emailConfirmed));
        return;
      case IncomingLinkKind.recovery:
        _linkTokens = _tokensFromLink();
        _emit(const OnlineBrowserState(OnlineGate.newPassword));
        return;
      case IncomingLinkKind.tooOld:
        _emit(const OnlineBrowserState(OnlineGate.linkTooOld));
        return;
      case IncomingLinkKind.none:
        break;
    }

    final TabLock? lock = _tabLock;
    if (lock != null) {
      final TabLease? lease = await lock.tryAcquire();
      if (lease == null) {
        _setHeldByAnotherTab(true);
        _emit(const OnlineBrowserState(OnlineGate.signIn));
        return;
      }
      _takeLease(lease);
    }
    await _openFromVault();
  }

  void _takeLease(TabLease lease) {
    _lease = lease;
    lease.lost.listen((_) {
      if (_disposed) return;
      unawaited(_loseTab());
    });
  }

  Future<void> _loseTab() async {
    _lease = null;
    _setHeldByAnotherTab(true);
    await _detachCopy();
    _isOpen = false;
    _epoch = null;
    _emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  @override
  Future<void> useHere() async {
    final TabLock? lock = _tabLock;
    if (lock == null) return;
    final TabLease? lease = await lock.tryAcquire(steal: true);
    if (lease == null) return;
    _takeLease(lease);
    _setHeldByAnotherTab(false);
    _emit(const OnlineBrowserState(OnlineGate.opening));
    await _openFromVault();
  }

  void _setHeldByAnotherTab(bool value) {
    if (_heldByAnotherTab == value) return;
    _heldByAnotherTab = value;
    if (!_tabChanges.isClosed) _tabChanges.add(null);
  }

  Future<void> _openFromVault() async {
    final VaultSnapshot snapshot;
    try {
      snapshot = await vault.readSnapshot();
    } catch (_) {
      _emit(const OnlineBrowserState(OnlineGate.signIn, noInternet: true));
      return;
    }
    final OnlineTokens? tokens = snapshot.tokens;
    if (tokens == null) {
      _emit(const OnlineBrowserState(OnlineGate.signIn));
      return;
    }

    // Stay unlocked: open at once from the kept rows, then sync behind.
    if (snapshot.hasStayKey && snapshot.epoch != null) {
      final List<int>? dataKey = await vault.readStayKey();
      if (dataKey != null) {
        try {
          final OnlineKeys keys = await OnlineKeys.fromDataKey(dataKey);
          final bool opened = await _openKept(
            tokens: tokens,
            snapshot: snapshot,
            epoch: snapshot.epoch!,
            keys: keys,
          );
          if (opened) return;
        } catch (_) {
          // The kept key did not fit any more. Ask for the passphrase.
        }
      }
    }

    _emit(const OnlineBrowserState(OnlineGate.passphrase));
  }

  Future<bool> _openKept({
    required OnlineTokens tokens,
    required VaultSnapshot snapshot,
    required int epoch,
    required OnlineKeys keys,
  }) async {
    final _OpenCopy copy = await _makeCopy(
      tokens: tokens,
      epoch: epoch,
      keys: keys,
      snapshot: snapshot,
    );
    try {
      if (snapshot.epoch == epoch) {
        await restoreFromCache(
          sync: copy.sync,
          db: copy.db,
          rows: snapshot.rows,
          cursor: snapshot.cursor,
          waiting: snapshot.waiting,
        );
      }
    } catch (_) {
      await copy.close();
      rethrow;
    }
    await _attachCopy(copy);
    _isOpen = true;
    _epoch = epoch;
    final int waiting = snapshot.waiting.length;
    _emit(
      OnlineBrowserState(
        OnlineGate.open,
        sync: OnlineState(
          stage: waiting > 0 ? OnlineStage.waiting : OnlineStage.synced,
          waiting: waiting,
        ),
      ),
    );
    unawaited(copy.sync.resume());
    unawaited(_mirrorCache());
    return true;
  }

  Future<_OpenCopy> _makeCopy({
    required OnlineTokens tokens,
    required int epoch,
    required OnlineKeys keys,
    required VaultSnapshot snapshot,
  }) async {
    final AuroraDatabase db = await openDatabase();
    final OnlineSync sync = OnlineSync(
      db: db,
      api: _api,
      clock: clock,
      userId: tokens.userId,
      epoch: epoch,
      keys: keys,
      deviceName: deviceName,
      browser: true,
      kdf: _kdf,
      timing: _timing,
      keeper: vault,
      cache: vault,
      prepared: snapshot.prepared,
    );
    return _OpenCopy(db: db, sync: sync);
  }

  Future<void> _attachCopy(_OpenCopy copy) async {
    await _detachCopy();
    _copy = copy;
    _syncSub = copy.sync.watch().listen(_onSyncState, onError: (_) {});
    copy.sync.setOnScreen(_onScreen);
  }

  void _onSyncState(OnlineState sync) {
    if (_disposed || !_isOpen) return;
    if (sync.stage == OnlineStage.signedOut) {
      unawaited(_handleSignedOut());
      return;
    }
    _emit(OnlineBrowserState(OnlineGate.open, sync: sync));
    unawaited(_mirrorCache());
  }

  Future<OnlineRemoteState> _remoteState() async {
    try {
      return await _api.state();
    } on OnlineSayHelloException {
      await _api.hello(deviceName, 'browser');
      return _api.state();
    }
  }

  Future<void> _handleSignedOut() async {
    if (!_isOpen) return;
    final int? epoch = _epoch;
    try {
      final OnlineRemoteState remote = await _remoteState();
      final OnlineRemoteCopy? copy = remote.copy;
      if (copy == null || (epoch != null && copy.epoch != epoch)) {
        await _forgetAndAskPassphrase();
        return;
      }
      // The server still has our copy. Something else signed us out.
      await _removedByPhone();
    } on OnlineException catch (e) {
      if (e.problem == OnlineProblem.signedOut) {
        await _removedByPhone();
        return;
      }
      // No answer right now. Keep the page as it is; the next visit checks
      // again.
      final OnlineSync? sync = _copy?.sync;
      if (sync != null) {
        _emit(OnlineBrowserState(OnlineGate.open, sync: sync.state));
      }
    }
  }

  Future<void> _forgetAndAskPassphrase() async {
    await _detachCopy();
    await vault.forgetCopy();
    _isOpen = false;
    _epoch = null;
    _emit(const OnlineBrowserState(OnlineGate.passphrase));
  }

  Future<void> _removedByPhone() async {
    await _detachCopy();
    await vault.clearAll();
    _isOpen = false;
    _epoch = null;
    _emit(const OnlineBrowserState(OnlineGate.signedOut));
  }

  Future<void> _detachCopy() async {
    await _syncSub?.cancel();
    _syncSub = null;
    final _OpenCopy? copy = _copy;
    _copy = null;
    if (copy != null) await copy.close();
  }

  // -------------------------------------------------------------------
  // Signing in and the gates

  @override
  Future<void> signIn(String email, String password) async {
    await _api.signIn(email, password);
    try {
      await _api.hello(deviceName, 'browser');
    } catch (_) {
      // The first sync says hello again.
    }
    _emit(const OnlineBrowserState(OnlineGate.passphrase));
  }

  @override
  Future<void> forgotPassword(String email) async {
    await _api.recover(email, redirectTo: redirectUrl);
  }

  @override
  Future<void> setPassword(String password) async {
    final OnlineTokens? link = _linkTokens;
    if (link == null) throw const OnlineException(OnlineProblem.service);
    final _MemoryTokens store = _MemoryTokens(link);
    final OnlineApi api = OnlineApi(
      baseUrl: baseUrl,
      publicKey: publicKey,
      client: client,
      tokens: store,
      now: _now,
      timeout: apiTimeout,
    );
    await api.setPassword(password);
    try {
      await api.signOutLocal();
    } catch (_) {
      // The new password is saved. Dropping the link tokens is enough.
    }
    _linkTokens = null;
    _emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  Future<void> _revokeIncomingTokens() async {
    final OnlineTokens? link = _tokensFromLink();
    if (link == null) return;
    final _MemoryTokens store = _MemoryTokens(link);
    final OnlineApi api = OnlineApi(
      baseUrl: baseUrl,
      publicKey: publicKey,
      client: client,
      tokens: store,
      now: _now,
      timeout: apiTimeout,
    );
    try {
      await api.signOutLocal();
    } catch (_) {
      // The tokens were never kept; nothing else to do.
    }
  }

  OnlineTokens? _tokensFromLink() {
    final String? access = _incoming.accessToken;
    final String? refresh = _incoming.refreshToken;
    if (access == null || refresh == null) return null;
    final int seconds = _incoming.expiresInSeconds ?? 3600;
    return OnlineTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: _now().toUtc().add(Duration(seconds: seconds)),
      userId: '',
    );
  }

  @override
  Future<void> unlock(String passphrase, {required bool stay}) async {
    final VaultSnapshot snapshot = await vault.readSnapshot();
    final OnlineTokens? tokens = snapshot.tokens;
    if (tokens == null) {
      _emit(const OnlineBrowserState(OnlineGate.signIn));
      throw const OnlineException(OnlineProblem.signedOut);
    }

    OnlineRemoteState? remote;
    try {
      remote = await _remoteState();
    } on OnlineException catch (e) {
      if (e.problem == OnlineProblem.signedOut) {
        await _removedByPhone();
        rethrow;
      }
      if (e.problem != OnlineProblem.offline &&
          e.problem != OnlineProblem.service) {
        rethrow;
      }
    }

    final int epoch;
    final OnlineKeys keys;
    if (remote != null) {
      final OnlineRemoteCopy? copy = remote.copy;
      if (copy == null) {
        throw const OnlineException(OnlineProblem.service);
      }
      if (snapshot.epoch != null && snapshot.epoch != copy.epoch) {
        await vault.forgetCopy();
      }
      final KdfInfo info = KdfInfo.parse(copy.kdf);
      final List<int> kek = await deriveKek(
        passphrase: passphrase,
        salt: info.salt,
        rounds: info.rounds,
        kdf: _kdf,
      );
      final List<int> dataKey = await openWrapped(
        wrapped: copy.wrapped,
        kek: kek,
        userId: tokens.userId,
      );
      keys = await OnlineKeys.fromDataKey(dataKey);
      epoch = copy.epoch;
      await vault.saveCopyMeta(
        epoch: epoch,
        kdfJson: copy.kdf,
        wrapped: copy.wrapped,
      );
      if (stay) {
        await vault.saveStayKey(dataKey);
      } else {
        await vault.clearStayKey();
      }
    } else {
      final Object? kdfJson = snapshot.kdfJson;
      final String? wrapped = snapshot.wrapped;
      if (snapshot.epoch == null || kdfJson == null || wrapped == null) {
        throw const OnlineException(OnlineProblem.offline);
      }
      final KdfInfo info = KdfInfo.parse(kdfJson);
      final List<int> kek = await deriveKek(
        passphrase: passphrase,
        salt: info.salt,
        rounds: info.rounds,
        kdf: _kdf,
      );
      final List<int> dataKey = await openWrapped(
        wrapped: wrapped,
        kek: kek,
        userId: tokens.userId,
      );
      keys = await OnlineKeys.fromDataKey(dataKey);
      epoch = snapshot.epoch!;
      if (stay) {
        await vault.saveStayKey(dataKey);
      } else {
        await vault.clearStayKey();
      }
    }

    _emit(const OnlineBrowserState(OnlineGate.loading, progress: 0.15));

    final bool haveCache = snapshot.epoch == epoch && snapshot.rows.isNotEmpty;
    if (remote == null && !haveCache) {
      _emit(const OnlineBrowserState(OnlineGate.passphrase));
      throw const OnlineException(OnlineProblem.offline);
    }

    final _OpenCopy copy;
    try {
      copy = await _makeCopy(
        tokens: tokens,
        epoch: epoch,
        keys: keys,
        snapshot: snapshot,
      );
    } catch (_) {
      _emit(const OnlineBrowserState(OnlineGate.passphrase));
      rethrow;
    }
    try {
      if (haveCache) {
        await restoreFromCache(
          sync: copy.sync,
          db: copy.db,
          rows: snapshot.rows,
          cursor: snapshot.cursor,
          waiting: snapshot.waiting,
        );
        _emit(const OnlineBrowserState(OnlineGate.loading, progress: 0.4));
        await _attachCopy(copy);
        _emit(const OnlineBrowserState(OnlineGate.loading, progress: 0.6));
        await copy.sync.resume();
      } else {
        _emit(const OnlineBrowserState(OnlineGate.loading, progress: 0.4));
        await _attachCopy(copy);
        _emit(const OnlineBrowserState(OnlineGate.loading, progress: 0.6));
        await copy.sync.join(replace: false);
      }
    } catch (e) {
      await _detachCopy();
      _emit(const OnlineBrowserState(OnlineGate.passphrase));
      rethrow;
    }
    _isOpen = true;
    _epoch = epoch;
    await _mirrorCache();
    _emit(OnlineBrowserState(OnlineGate.open, sync: copy.sync.state));
  }

  @override
  Future<void> syncNow() async {
    await _copy?.sync.syncNow();
  }

  @override
  Future<void> signOut() async {
    try {
      await _api.signOutLocal();
    } catch (_) {
      // Offline: signing out here still finishes the job.
    }
    await _detachCopy();
    await vault.clearAll();
    _isOpen = false;
    _epoch = null;
    _linkTokens = null;
    _emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  @override
  void toSignIn() {
    _emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  // -------------------------------------------------------------------
  // The page's own rhythm

  void setOnScreen(bool onScreen) {
    _onScreen = onScreen;
    _copy?.sync.setOnScreen(onScreen);
  }

  Future<void> resume() async {
    await _copy?.sync.resume();
  }

  Future<void> networkBack() async {
    await _copy?.sync.networkBack();
  }

  /// The laptop shell's session over the open database.
  BrowserSession? buildSession() {
    final _OpenCopy? copy = _copy;
    if (copy == null || !_isOpen) return null;
    return OnlineBrowserSession(copy.db, clock, onClose: copy.close);
  }

  // -------------------------------------------------------------------
  // Keeping the vault in step while the core's cache hook is being wired

  Future<void> _mirrorCache() async {
    if (_mirroring) {
      _mirrorAgain = true;
      return;
    }
    _mirroring = true;
    try {
      do {
        _mirrorAgain = false;
        await _mirrorOnce();
      } while (_mirrorAgain && !_disposed);
    } catch (_) {
      // The cache is best-effort until the next sync.
    } finally {
      _mirroring = false;
    }
  }

  Future<void> _mirrorOnce() async {
    final _OpenCopy? copy = _copy;
    final int? epoch = _epoch;
    if (copy == null || epoch == null || _disposed) return;

    final List<QueryRow> cursorRows = await copy.db
        .customSelect("SELECT value FROM settings WHERE key = 'online.cursor'")
        .get();
    var cursor = 0;
    if (cursorRows.isNotEmpty) {
      final String raw = cursorRows.first.read<String>('value');
      final List<String> parts = raw.split(':');
      if (parts.length == 2 && int.tryParse(parts[0]) == epoch) {
        cursor = int.tryParse(parts[1]) ?? 0;
      }
    }
    final List<SyncMark> marks = await copy.db.select(copy.db.syncMarks).get();
    final String key =
        '$cursor:${copy.sync.state.waiting}:${marks.map((SyncMark m) => '${m.tbl}/${m.pk}/${m.stamp}/${m.dirty}').join('|')}';
    if (key == _mirrorKey) return;
    _mirrorKey = key;

    final SyncSchema schema = await SyncSchema.load(copy.db);
    final List<OnlinePullRow> pulled = <OnlinePullRow>[];
    final List<OnlinePushedRow> waiting = <OnlinePushedRow>[];
    for (final SyncMark mark in marks) {
      if (mark.tbl == 'settings' && isDeviceOnlyMark(mark.tbl, mark.pk)) {
        continue;
      }
      final SyncTable? table = schema[mark.tbl];
      if (table == null) continue;
      final List<Object?> pk = decodePk(mark.pk);
      if (pk.length != table.primaryKey.length) continue;
      final Map<String, Object?>? row = await readRow(
        copy.db,
        schema,
        mark.tbl,
        pk,
      );
      final SealedRow sealed = await sealRow(
        keys: copy.sync.keys,
        userId: copy.sync.userId,
        epoch: copy.sync.epoch,
        table: mark.tbl,
        primaryKey: pk,
        data: row,
        stamp: mark.stamp,
      );
      if (mark.dirty) {
        waiting.add(
          OnlinePushedRow(k: sealed.k, stamp: mark.stamp, body: sealed.body),
        );
      } else {
        pulled.add(
          OnlinePullRow(
            k: sealed.k,
            stamp: mark.stamp,
            seq: 0,
            body: sealed.body,
          ),
        );
      }
    }
    await vault.savePulled(epoch, pulled, cursor);
    await vault.saveWaiting(epoch, waiting);
  }

  // -------------------------------------------------------------------

  void _emit(OnlineBrowserState next) {
    if (_disposed) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  void dispose() {
    _disposed = true;
    unawaited(_detachCopy());
    unawaited(_lease?.release());
    _lease = null;
    _states.close();
    _tabChanges.close();
  }
}

final class _OpenCopy {
  _OpenCopy({required this.db, required this.sync});

  final AuroraDatabase db;
  final OnlineSync sync;
  bool _closed = false;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    sync.dispose();
    try {
      await db.close();
    } catch (_) {
      // Already closed.
    }
  }
}

final class _MemoryTokens implements TokenStore {
  _MemoryTokens(this._tokens);

  OnlineTokens? _tokens;

  @override
  Future<OnlineTokens?> read() async => _tokens;

  @override
  Future<void> save(OnlineTokens tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;
}
