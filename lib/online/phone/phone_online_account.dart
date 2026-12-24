/// The phone's Aurora online account: keys and tokens in secure storage, one
/// sync engine per environment, and the state the Settings pane watches.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:http/http.dart' as http;

import '../../data/aurora_database.dart';
import '../../data/time.dart';
import '../core/online_core.dart';
import '../online_config.dart';
import '../online_ports.dart';
import 'engine_port.dart';
import 'native_kdf.dart';
import 'online_store.dart';

/// What the shell does on the app's life cycle. The Settings pane only sees
/// [OnlineAccount]; the environment owns the rest.
abstract interface class OnlinePhone {
  /// Load the kept copy and start the engine after the first frame.
  Future<void> start();

  /// The app came back: sync now and keep the 20 second rhythm running.
  Future<void> resume();

  /// The app went to the background: stop the 20 second rhythm.
  void pause();

  /// The environment is being replaced or closed: stop everything.
  Future<void> dispose();
}

/// The small part of [OnlineSync] the account drives, so tests can watch
/// what survives a restart without depending on unfinished engine moves.
abstract interface class PhoneEngine {
  OnlineState get state;
  Stream<OnlineState> watch();
  int get epoch;
  List<int>? get dataKey;
  Future<void> start();
  Future<void> resume();
  void setOnScreen(bool onScreen);
  Future<void> syncNow();
  Future<void> enableFollowing();
  Future<void> disableFollowing();
  Future<void> uploadFirstCopy(
    String passphrase, {
    required void Function(double) onProgress,
  });
  Future<void> changePassphrase(
    String passphrase, {
    required void Function(double) onProgress,
  });
  Future<void> carryOn({required void Function(double) onProgress});
  Future<void> join({required bool replace});
  void dispose();
}

typedef PhoneEngineFactory = PhoneEngine Function({
  required int epoch,
  required OnlineKeys keys,
  required String userId,
  OnlineKeeper? keeper,
  PreparedCopy? prepared,
});

final class _SyncEngine implements PhoneEngine {
  _SyncEngine(this._sync);

  final OnlineSync _sync;

  @override
  OnlineState get state => _sync.state;

  @override
  Stream<OnlineState> watch() => _sync.watch();

  @override
  int get epoch => _sync.epoch;

  @override
  List<int>? get dataKey => _sync.keys.dataKey.bytes;

  @override
  Future<void> start() => _sync.start();

  @override
  Future<void> resume() => _sync.resume();

  @override
  void setOnScreen(bool onScreen) => _sync.setOnScreen(onScreen);

  @override
  Future<void> syncNow() => _sync.syncNow();

  @override
  Future<void> enableFollowing() => _sync.enableFollowing();

  @override
  Future<void> disableFollowing() => _sync.disableFollowing();

  @override
  Future<void> uploadFirstCopy(
    String passphrase, {
    required void Function(double) onProgress,
  }) => _sync.uploadFirstCopy(passphrase, onProgress: onProgress);

  @override
  Future<void> changePassphrase(
    String passphrase, {
    required void Function(double) onProgress,
  }) => _sync.changePassphrase(passphrase, onProgress: onProgress);

  @override
  Future<void> carryOn({required void Function(double) onProgress}) =>
      _sync.carryOn(onProgress: onProgress);

  @override
  Future<void> join({required bool replace}) => _sync.join(replace: replace);

  @override
  void dispose() => _sync.dispose();
}

/// The phone's account over secure storage, [OnlineApi] and [OnlineSync].
final class PhoneOnlineAccount implements OnlineAccount, OnlinePhone {
  PhoneOnlineAccount({
    required AuroraDatabase db,
    required AppClock clock,
    required OnlineSecretStore store,
    required String deviceName,
    Kdf kdf = const NativeKdf(),
    http.Client? client,
    OnlineSyncTiming timing = const OnlineSyncTiming(),
    String? baseUrl,
    String? publicKey,
    String? address,
    Duration credentialLifetime = const Duration(minutes: 15),
    bool announceEngine = true,
    PhoneEngineFactory? engineFactory,
  }) : _db = db,
       _clock = clock,
       _store = store,
       _deviceName = deviceName,
       _kdf = kdf,
       _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timing = timing,
       _baseUrl = baseUrl ?? onlineUrl,
       _publicKey = publicKey ?? onlineKey,
       _address = address ?? onlineAddress,
       _credentialLifetime = credentialLifetime,
       _announceEngine = announceEngine,
       _engineFactory = engineFactory {
    _tokenStore = SecureTokenStore(store);
    _api = OnlineApi(
      baseUrl: _baseUrl,
      publicKey: _publicKey,
      client: _client,
      tokens: _tokenStore,
      now: () => _clock.now().toUtc(),
    );
  }

  final AuroraDatabase _db;
  final AppClock _clock;
  final OnlineSecretStore _store;
  final String _deviceName;
  final Kdf _kdf;
  final http.Client _client;
  final bool _ownsClient;
  final OnlineSyncTiming _timing;
  final String _baseUrl;
  final String _publicKey;
  final String _address;
  final Duration _credentialLifetime;
  final bool _announceEngine;
  final PhoneEngineFactory? _engineFactory;

  late final SecureTokenStore _tokenStore;
  late final OnlineApi _api;

  bool _loaded = false;
  bool _started = false;
  bool _disposed = false;
  bool _storageFailed = false;
  bool _signedOut = false;
  bool _copyKept = false;

  String? _email;
  String? _userId;
  int? _epoch;
  List<int>? _dataKey;
  PreparedCopy? _prepared;
  ({int epoch, List<int> dataKey})? _pendingJoin;
  bool _joiningStored = false;
  bool _joiningReplace = false;
  bool _signOutOwed = false;
  bool _signOutNeedsLogin = false;
  Future<void>? _signingOut;
  DateTime? _copySynced;

  String? _loginEmail;
  String? _loginPassword;
  Timer? _forgetTimer;

  PhoneEngine? _engine;
  StreamSubscription<OnlineState>? _engineSub;
  ReceivePort? _enginePort;

  OnlineMove? _moveOverride;
  double _moveProgress = 0;
  Timer? _joinTicker;

  OnlineState _state = const OnlineState();
  final StreamController<OnlineState> _changes =
      StreamController<OnlineState>.broadcast(sync: true);

  @override
  String get address => _address;

  @override
  OnlineState get state => _state;

  @override
  DateTime? get copySynced => _copySynced;

  @override
  Stream<OnlineState> watch() {
    late StreamController<OnlineState> controller;
    StreamSubscription<OnlineState>? sub;
    controller = StreamController<OnlineState>(
      onListen: () {
        controller.add(_state);
        sub = _changes.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
      },
      onCancel: () async {
        await sub?.cancel();
        sub = null;
      },
    );
    return controller.stream;
  }

  // -------------------------------------------------------------------
  // Life cycle and storage

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    await _load();
  }

  Future<void> _load() async {
    try {
      final OnlineTokens? tokens = await _tokenStore.read();
      final String? userId = await _store.read(kOnlineUserIdKey);
      final String? email = await _store.read(kOnlineEmailKey);
      final String? epochText = await _store.read(kOnlineEpochKey);
      final String? dataKeyText = await _store.read(kOnlineDataKeyKey);
      final String? preparedText = await _store.read(kOnlinePreparedKey);
      final String? joiningText = await _store.read(kOnlineJoiningKey);
      _signOutOwed = await _store.read(kOnlineSignOutKey) != null;
      _signOutNeedsLogin = _signOutOwed && tokens == null;
      _joiningStored = joiningText != null;
      _joiningReplace = joiningText == 'replace';
      _userId = (userId == null || userId.isEmpty) ? tokens?.userId : userId;
      _email = (email == null || email.isEmpty) ? tokens?.email : email;
      final int? epoch = epochText == null ? null : int.tryParse(epochText);
      final List<int>? dataKey = decodeDataKey(dataKeyText);
      if (epoch != null && dataKey != null) {
        _epoch = epoch;
        _dataKey = dataKey;
      }
      _prepared = PreparedCopy.decode(preparedText);
    } catch (_) {
      _storageFailed = true;
    }
  }

  Future<bool> _isFollowing() async {
    try {
      final rows = await _db
          .customSelect('SELECT following FROM sync_state WHERE id = 1')
          .get();
      if (rows.isEmpty) return false;
      return rows.first.read<int>('following') != 0;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> start() async {
    if (_disposed || _started) return;
    _started = true;
    await _ensureLoaded();
    if (!_storageFailed) unawaited(retrySignOut());
    if (_storageFailed) {
      _signedOut = true;
      _copyKept = false;
      _emitLocal(stage: OnlineStage.signedOut);
      return;
    }
    final OnlineTokens? tokens = await _tokenStore.read();
    final bool following = await _isFollowing();
    if (_joiningStored &&
        tokens != null &&
        _epoch != null &&
        _dataKey != null) {
      final PhoneEngine engine = await _createEngine(_epoch!, _dataKey!);
      await engine.start();
      _copyKept = false;
      _signedOut = false;
      _beginMove(OnlineMove.joining);
      _startJoinTicker();
      unawaited(_runJoin(engine, _joiningReplace));
      return;
    }
    if (_prepared != null && tokens != null) {
      await _startPrepared(_prepared!);
      return;
    }
    if (_epoch != null && _dataKey != null) {
      if (following && tokens != null) {
        final PhoneEngine engine = await _createEngine(_epoch!, _dataKey!);
        await engine.start();
        engine.setOnScreen(true);
        _emitFromEngine();
        unawaited(engine.resume());
        return;
      }
      if (!following) {
        _copyKept = true;
        _signedOut = false;
        _emitLocal(stage: OnlineStage.off);
        return;
      }
      _signedOut = true;
      _copyKept = false;
      _emitLocal(stage: OnlineStage.signedOut);
      return;
    }
    _emitLocal(stage: _signedOut ? OnlineStage.signedOut : OnlineStage.off);
  }

  @override
  Future<void> resume() async {
    await _ensureLoaded();
    if (_disposed) return;
    unawaited(retrySignOut());
    final PhoneEngine? engine = _engine;
    if (engine != null) {
      engine.setOnScreen(true);
      await engine.resume();
      return;
    }
    if (!_started) {
      await start();
      return;
    }
    if (_signedOut || _storageFailed) return;
    if (_joiningStored && _epoch != null && _dataKey != null) {
      final OnlineTokens? tokens = await _tokenStore.read();
      if (tokens == null) return;
      final PhoneEngine next = await _createEngine(_epoch!, _dataKey!);
      await next.start();
      next.setOnScreen(true);
      _copyKept = false;
      _beginMove(OnlineMove.joining);
      _startJoinTicker();
      unawaited(_runJoin(next, _joiningReplace));
      return;
    }
    if (_prepared != null) {
      final OnlineTokens? tokens = await _tokenStore.read();
      if (tokens != null) await _startPrepared(_prepared!);
      return;
    }
    if (_epoch != null && _dataKey != null && !_copyKept) {
      final OnlineTokens? tokens = await _tokenStore.read();
      if (tokens == null) return;
      final PhoneEngine next = await _createEngine(_epoch!, _dataKey!);
      await next.start();
      next.setOnScreen(true);
      await next.resume();
    }
  }

  @override
  void pause() {
    _engine?.setOnScreen(false);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _forgetCredentials();
    _stopJoinTicker();
    await _disposeEngine();
    if (_ownsClient) _client.close();
    await _changes.close();
  }

  // -------------------------------------------------------------------
  // Engine plumbing

  PhoneEngine _newEngine({
    required int epoch,
    required OnlineKeys keys,
    required String userId,
    OnlineKeeper? keeper,
    PreparedCopy? prepared,
  }) {
    final PhoneEngineFactory? factory = _engineFactory;
    if (factory != null) {
      return factory(
        epoch: epoch,
        keys: keys,
        userId: userId,
        keeper: keeper,
        prepared: prepared,
      );
    }
    return _SyncEngine(
      OnlineSync(
        db: _db,
        api: _api,
        clock: _clock,
        userId: userId,
        epoch: epoch,
        keys: keys,
        deviceName: _deviceName,
        browser: false,
        kdf: _kdf,
        timing: _timing,
        keeper: keeper,
        prepared: prepared,
      ),
    );
  }

  Future<PhoneEngine> _createEngine(
    int epoch,
    List<int> dataKey, {
    PreparedCopy? prepared,
  }) async {
    await _disposeEngine();
    final String userId = _userId ?? '';
    final OnlineKeys keys = await OnlineKeys.fromDataKey(dataKey);
    final PhoneEngine engine = _newEngine(
      epoch: epoch,
      keys: keys,
      userId: userId,
      keeper: _PhoneKeeper(this),
      prepared: prepared,
    );
    _engine = engine;
    _engineSub = engine.watch().listen(_onEngineState);
    _announcePort();
    return engine;
  }

  Future<void> _disposeEngine() async {
    final StreamSubscription<OnlineState>? sub = _engineSub;
    _engineSub = null;
    if (sub != null) await sub.cancel();
    final PhoneEngine? engine = _engine;
    _engine = null;
    if (engine != null) engine.dispose();
    _removePort();
  }

  void _announcePort() {
    if (!_announceEngine || _enginePort != null) return;
    final ReceivePort port = ReceivePort();
    port.listen((Object? message) {
      if (message is SendPort) message.send(true);
    });
    IsolateNameServer.registerPortWithName(
      port.sendPort,
      kOnlineEnginePortName,
    );
    _enginePort = port;
  }

  void _removePort() {
    final ReceivePort? port = _enginePort;
    if (port == null) return;
    _enginePort = null;
    IsolateNameServer.removePortNameMapping(kOnlineEnginePortName);
    port.close();
  }

  void _onEngineState(OnlineState next) {
    if (_disposed || _signedOut) return;
    if (next.stage == OnlineStage.signedOut) {
      _handleSignedOut();
      return;
    }
    if (next.stage == OnlineStage.synced) {
      _signedOut = false;
      _copyKept = false;
      _pendingJoin = null;
      if (_joiningStored) {
        _joiningStored = false;
        unawaited(_store.delete(kOnlineJoiningKey));
      }
    }
    _emitFromEngineState(next);
  }

  void _handleSignedOut() {
    if (_disposed || _signedOut) return;
    _signedOut = true;
    _copyKept = false;
    _joiningStored = false;
    _moveOverride = null;
    _moveProgress = 0;
    _stopJoinTicker();
    unawaited(_tokenStore.clear());
    unawaited(_store.delete(kOnlineJoiningKey));
    unawaited(_disposeEngine());
    _emitLocal(stage: OnlineStage.signedOut);
  }

  List<int> _placeholderKey() => List<int>.filled(kOnlineKeyLength, 1);

  // -------------------------------------------------------------------
  // State

  void _emitState(OnlineState next) {
    if (_disposed) return;
    _state = OnlineState(
      stage: next.stage,
      move: next.move,
      progress: next.progress,
      waiting: next.waiting,
      lastSynced: next.lastSynced,
      trying: next.trying,
      copyKept: next.copyKept,
      email: next.email,
      signOut: !_signOutOwed
          ? OnlineSignOut.none
          : _signOutNeedsLogin
          ? OnlineSignOut.needsLogin
          : OnlineSignOut.waiting,
    );
    if (!_changes.isClosed) _changes.add(_state);
  }

  void _emitAgain() => _emitState(_state);

  void _emitLocal({OnlineStage? stage}) {
    final OnlineStage nextStage =
        stage ?? (_signedOut ? OnlineStage.signedOut : OnlineStage.off);
    _emitState(
      OnlineState(
        stage: nextStage,
        waiting: _state.waiting,
        lastSynced: _state.lastSynced,
        copyKept: nextStage == OnlineStage.off ? _copyKept : false,
        email: _email,
      ),
    );
  }

  void _emitFromEngine() {
    final PhoneEngine? engine = _engine;
    if (engine == null) {
      _emitLocal();
      return;
    }
    final OnlineState next = engine.state;
    if (next.stage == OnlineStage.signedOut && !_signedOut) {
      _handleSignedOut();
      return;
    }
    _emitFromEngineState(next);
  }

  void _emitFromEngineState(OnlineState next) {
    final OnlineMove? move = _moveOverride;
    final double progress = move != null
        ? (_moveProgress < 0 ? 0 : (_moveProgress > 1 ? 1 : _moveProgress))
        : next.progress;
    _emitState(
      OnlineState(
        stage: move != null ? OnlineStage.moving : next.stage,
        move: move ?? next.move,
        progress: progress,
        waiting: next.waiting,
        lastSynced: next.lastSynced,
        trying: next.trying,
        copyKept: _copyKept && next.stage == OnlineStage.off,
        email: _email,
      ),
    );
  }

  void _beginMove(OnlineMove move) {
    _moveOverride = move;
    _moveProgress = 0;
    _emitFromEngine();
  }

  void _onMoveProgress(double progress) {
    if (_disposed) return;
    _moveProgress = progress;
    if (_moveOverride != null) _emitFromEngine();
  }

  void _finishMove() {
    _moveOverride = null;
    _moveProgress = 0;
    _stopJoinTicker();
    if (!_disposed) _emitFromEngine();
  }

  void _handleMoveError(Object error) {
    _moveOverride = null;
    _moveProgress = 0;
    _stopJoinTicker();
    if (_disposed) return;
    if (error is OnlineException) {
      if (error.problem == OnlineProblem.signedOut) {
        _handleSignedOut();
        return;
      }
      final OnlineStage stage = error.problem == OnlineProblem.offline
          ? OnlineStage.waiting
          : OnlineStage.failing;
      _emitState(
        OnlineState(
          stage: stage,
          waiting: _state.waiting,
          lastSynced: _state.lastSynced,
          copyKept: _copyKept && stage == OnlineStage.off,
          email: _email,
        ),
      );
      return;
    }
    _emitState(
      OnlineState(
        stage: OnlineStage.failing,
        waiting: _state.waiting,
        lastSynced: _state.lastSynced,
        copyKept: false,
        email: _email,
      ),
    );
  }

  // -------------------------------------------------------------------
  // Login

  String get _redirect => 'https://$_address/';

  void _rememberCredentials(String email, String password) {
    _loginEmail = email;
    _loginPassword = password;
    _forgetTimer?.cancel();
    _forgetTimer = Timer(_credentialLifetime, _forgetCredentials);
  }

  void _forgetCredentials() {
    _forgetTimer?.cancel();
    _forgetTimer = null;
    _loginEmail = null;
    _loginPassword = null;
  }

  @override
  Future<void> createLogin(String email, String password) async {
    await _ensureLoaded();
    final String trimmed = email.trim();
    try {
      await _api.signUp(trimmed, password, redirectTo: _redirect);
      _rememberCredentials(trimmed, password);
    } catch (_) {
      _forgetCredentials();
      rethrow;
    }
  }

  @override
  Future<void> sendLinkAgain() async {
    await _ensureLoaded();
    final String? email = _loginEmail;
    if (email == null) throw const OnlineException(OnlineProblem.service);
    await _api.resend(email, redirectTo: _redirect);
  }

  @override
  Future<OnlineFound> signIn([String? email, String? password]) async {
    await _ensureLoaded();
    final String? useEmail = email ?? _loginEmail;
    final String? usePassword = password ?? _loginPassword;
    if (useEmail == null || usePassword == null) {
      throw const OnlineException(OnlineProblem.service);
    }
    final OnlineTokens tokens = await _api.signIn(useEmail.trim(), usePassword);
    final String newUserId = tokens.userId;
    final String resolvedEmail = tokens.email ?? useEmail.trim();
    if (_userId != null && _userId != newUserId) {
      await _clearKeptCopy(includeTokens: false);
      _epoch = null;
      _dataKey = null;
      _prepared = null;
      _copyKept = false;
      _pendingJoin = null;
    }
    _userId = newUserId;
    _email = resolvedEmail;
    try {
      await _store.write(kOnlineUserIdKey, newUserId);
      await _store.write(kOnlineEmailKey, resolvedEmail);
    } catch (_) {
      _storageFailed = true;
    }
    final OnlineRemoteState remote = await _api.hello(_deviceName, 'phone');
    _copySynced = remote.copy?.synced == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            remote.copy!.synced!,
            isUtc: true,
          );
    _forgetCredentials();
    unawaited(retrySignOut());
    _signedOut = false;
    _copyKept = _epoch != null && _dataKey != null;
    _emitLocal(stage: OnlineStage.off);
    return remote.copy == null ? OnlineFound.nothing : OnlineFound.copy;
  }

  // -------------------------------------------------------------------
  // Turning on and joining

  @override
  Future<void> startNewCopy(String passphrase) async {
    await _ensureLoaded();
    final OnlineTokens? tokens = await _tokenStore.read();
    if (tokens == null) throw const OnlineException(OnlineProblem.signedOut);
    _userId ??= tokens.userId;
    _email ??= tokens.email;
    final PhoneEngine engine = await _createEngine(0, _placeholderKey());
    await engine.start();
    _beginMove(OnlineMove.firstUpload);
    unawaited(_runFirstUpload(engine, passphrase));
  }

  Future<void> _runFirstUpload(PhoneEngine engine, String passphrase) async {
    try {
      await engine.uploadFirstCopy(passphrase, onProgress: _onMoveProgress);
    } catch (error) {
      _handleMoveError(error);
      return;
    }
    if (_disposed) return;
    await _adoptEngineKey(engine);
    _copyKept = false;
    _signedOut = false;
    _finishMove();
  }

  @override
  Future<void> changePassphrase(String passphrase) async {
    await _ensureLoaded();
    final PhoneEngine? engine = _engine;
    if (engine == null) {
      throw OnlineException(
        _signedOut ? OnlineProblem.signedOut : OnlineProblem.offline,
      );
    }
    try {
      await _api.state();
    } on OnlineException catch (error) {
      throw OnlineException(error.problem);
    } catch (_) {
      throw const OnlineException(OnlineProblem.service);
    }
    _beginMove(OnlineMove.newPassphrase);
    unawaited(_runChangePassphrase(engine, passphrase));
  }

  Future<void> _runChangePassphrase(
    PhoneEngine engine,
    String passphrase,
  ) async {
    try {
      await engine.changePassphrase(passphrase, onProgress: _onMoveProgress);
    } catch (error) {
      _handleMoveError(error);
      return;
    }
    if (_disposed) return;
    await _adoptEngineKey(engine);
    // The commit already made every other device's copy stale. This ends
    // their sign-in too.
    await _signOutOthers();
    _copyKept = false;
    _signedOut = false;
    _finishMove();
  }

  @override
  Future<bool> unlock(String passphrase) async {
    await _ensureLoaded();
    final String? userId = _userId;
    if (userId == null) throw const OnlineException(OnlineProblem.signedOut);
    final OnlineRemoteState remote = await _api.state();
    final OnlineRemoteCopy? copy = remote.copy;
    if (copy == null) {
      _copySynced = null;
      _pendingJoin = null;
      return false;
    }

    final List<int> dataKey;
    try {
      final KdfInfo info = KdfInfo.parse(copy.kdf);
      final List<int> kek = await deriveKek(
        passphrase: passphrase,
        salt: info.salt,
        rounds: info.rounds,
        kdf: _kdf,
      );
      dataKey = await openWrapped(
        wrapped: copy.wrapped,
        kek: kek,
        userId: userId,
      );
    } on OnlineKeyException {
      throw const OnlineException(OnlineProblem.wrongPassphrase);
    }
    _copySynced = copy.synced == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(copy.synced!, isUtc: true);

    final bool same =
        _epoch == copy.epoch &&
        _dataKey != null &&
        _sameKey(_dataKey!, dataKey);
    if (same) {
      _pendingJoin = null;
      _copyKept = false;
      _signedOut = false;
      final PhoneEngine engine = await _createEngine(copy.epoch, dataKey);
      await engine.start();
      await engine.enableFollowing();
      _finishMove();
      unawaited(engine.resume());
      return true;
    }
    _pendingJoin = (epoch: copy.epoch, dataKey: dataKey);
    return false;
  }

  bool _sameKey(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  @override
  Future<void> join({required bool replace}) async {
    final ({int epoch, List<int> dataKey})? pending = _pendingJoin;
    if (pending == null || _userId == null) {
      throw const OnlineException(OnlineProblem.signedOut);
    }
    try {
      await _store.write(kOnlineEpochKey, '${pending.epoch}');
      await _store.write(kOnlineDataKeyKey, b64url(pending.dataKey));
      await _store.write(kOnlineJoiningKey, replace ? 'replace' : 'together');
      await _store.delete(kOnlinePreparedKey);
    } catch (_) {
      _storageFailed = true;
      throw const OnlineException(OnlineProblem.signedOut);
    }
    _pendingJoin = null;
    _epoch = pending.epoch;
    _dataKey = List<int>.of(pending.dataKey);
    _prepared = null;
    _joiningStored = true;
    _joiningReplace = replace;
    _copyKept = false;
    _signedOut = false;
    final PhoneEngine engine = await _createEngine(
      pending.epoch,
      pending.dataKey,
    );
    await engine.start();
    _beginMove(OnlineMove.joining);
    _startJoinTicker();
    unawaited(_runJoin(engine, replace));
  }

  Future<void> _runJoin(PhoneEngine engine, bool replace) async {
    try {
      await engine.join(replace: replace);
    } catch (error) {
      _handleMoveError(error);
      return;
    }
    if (_disposed || _signedOut) return;
    _copyKept = false;
    _finishMove();
  }

  void _startJoinTicker() {
    _stopJoinTicker();
    _joinTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_moveOverride != OnlineMove.joining) return;
      _moveProgress = (_moveProgress + 0.04).clamp(0.0, 0.95).toDouble();
      _emitFromEngine();
    });
  }

  void _stopJoinTicker() {
    _joinTicker?.cancel();
    _joinTicker = null;
  }

  // -------------------------------------------------------------------
  // Moving a copy that was interrupted

  Future<void> _startPrepared(PreparedCopy prepared) async {
    final int epoch = _epoch ?? 0;
    final List<int> keyBytes = _dataKey ?? _placeholderKey();
    final PhoneEngine engine = await _createEngine(
      epoch,
      keyBytes,
      prepared: prepared,
    );
    await engine.start();
    _beginMove(prepared.move);
    unawaited(_runCarryOn(engine, prepared));
  }

  Future<void> _runCarryOn(PhoneEngine engine, PreparedCopy prepared) async {
    try {
      await engine.carryOn(onProgress: _onMoveProgress);
    } catch (error) {
      _handleMoveError(error);
      return;
    }
    if (_disposed) return;
    await _adoptEngineKey(engine);
    if (prepared.move == OnlineMove.newPassphrase) {
      await _signOutOthers();
    }
    _copyKept = false;
    _signedOut = false;
    _finishMove();
  }

  /// Keeps what the engine committed, even when the keeper call has not
  /// reached storage yet. After a commit the engine's own key is the copy.
  Future<void> _adoptEngineKey(PhoneEngine engine) async {
    final int epoch = engine.epoch;
    final List<int>? key = engine.dataKey;
    if (epoch <= 0 || key == null || key.length != kOnlineKeyLength) return;
    if (_epoch == epoch && _dataKey != null && _sameKey(_dataKey!, key)) return;
    try {
      await _copyLive(epoch, key);
    } catch (_) {
      // The keeper will write it; in-memory state still has the key.
      _epoch = epoch;
      _dataKey = List<int>.of(key);
      _prepared = null;
    }
  }

  // -------------------------------------------------------------------
  // Sync, devices and turning off

  @override
  Future<void> syncNow() async {
    await _ensureLoaded();
    final PhoneEngine? engine = _engine;
    if (engine == null) return;
    await engine.syncNow();
  }

  @override
  Future<List<OnlineDevice>> devices() async {
    await _ensureLoaded();
    final List<OnlineDeviceInfo> list = await _api.devices();
    return <OnlineDevice>[
      for (final OnlineDeviceInfo device in list)
        OnlineDevice(
          id: device.id,
          name: device.name,
          seen: device.seen,
          browser: device.browser,
          me: device.me,
        ),
    ];
  }

  @override
  Future<void> signOutDevice(String? id) async {
    await _ensureLoaded();
    await _api.removeDevice(id);
  }

  @override
  Future<void> turnOff({required bool deleteCopy}) async {
    await _ensureLoaded();
    if (deleteCopy) {
      final OnlineTokens? tokens = await _tokenStore.read();
      if (tokens == null) {
        throw const OnlineException(OnlineProblem.signedOut);
      }
      await _api.removeDevice(null);
      await _signOutDone();
      await _api.deleteCopy();
      try {
        await _api.signOutLocal();
      } catch (_) {
        await _tokenStore.clear();
      }
    } else {
      // Without internet, turning off here still works and keeps the copy.
      // The others are signed out as soon as it can be done.
      await _signOutOthers();
    }
    await _stopFollowingAndEngine();
    if (deleteCopy) {
      _copyKept = false;
      _signedOut = false;
      _pendingJoin = null;
      await _clearKeptCopy();
      _email = null;
      _userId = null;
    } else {
      _copyKept = _epoch != null && _dataKey != null;
      _signedOut = false;
      _pendingJoin = null;
      _prepared = null;
      _joiningStored = false;
      try {
        await _store.delete(kOnlinePreparedKey);
        await _store.delete(kOnlineJoiningKey);
      } catch (_) {
        // The old live copy is still the one this phone kept.
      }
    }
    _emitLocal(stage: OnlineStage.off);
  }

  /// Signs every other device out, and remembers it for later when that
  /// doesn't work now. Never throws.
  Future<void> _signOutOthers() async {
    _signOutOwed = true;
    try {
      await _store.write(kOnlineSignOutKey, '1');
    } catch (_) {
      // Still tried now, and again while the app runs.
    }
    await retrySignOut();
  }

  @override
  Future<void> retrySignOut() async {
    await _ensureLoaded();
    if (_disposed || !_signOutOwed) return;
    // One at a time; a second call waits for the same answer.
    await (_signingOut ??= _trySignOut().whenComplete(
      () => _signingOut = null,
    ));
  }

  Future<void> _trySignOut() async {
    var needsLogin = false;
    try {
      if (await _tokenStore.read() == null) {
        needsLogin = true;
      } else {
        await _api.removeDevice(null);
        await _signOutDone();
      }
    } on OnlineException catch (error) {
      needsLogin = error.problem == OnlineProblem.signedOut;
    } catch (_) {
      // Tried again at the next start or when the app comes back.
    }
    _signOutNeedsLogin = _signOutOwed && needsLogin;
    _emitAgain();
  }

  Future<void> _signOutDone() async {
    _signOutOwed = false;
    _signOutNeedsLogin = false;
    try {
      await _store.delete(kOnlineSignOutKey);
    } catch (_) {
      // Then it is done once more at the next start, which does no harm.
    }
  }

  @override
  Future<void> forget() async {
    await _ensureLoaded();
    _forgetCredentials();
    _stopJoinTicker();
    try {
      await _stopFollowingAndEngine();
    } catch (_) {
      // The keys below must go all the same.
    }
    try {
      if (await _tokenStore.read() != null) await _api.signOutLocal();
    } catch (_) {
      // The login is removed from this phone below all the same.
    }
    _epoch = null;
    _dataKey = null;
    _prepared = null;
    _pendingJoin = null;
    _joiningStored = false;
    _joiningReplace = false;
    _signOutOwed = false;
    _signOutNeedsLogin = false;
    _copyKept = false;
    _copySynced = null;
    _signedOut = false;
    _email = null;
    _userId = null;
    _moveOverride = null;
    Object? failed;
    for (final String key in const <String>[
      kOnlineTokensKey,
      kOnlineDataKeyKey,
      kOnlinePreparedKey,
      kOnlineEpochKey,
      kOnlineJoiningKey,
      kOnlineEmailKey,
      kOnlineUserIdKey,
      kOnlineSignOutKey,
    ]) {
      try {
        await _store.delete(key);
      } catch (error) {
        failed = error;
      }
    }
    _emitLocal(stage: OnlineStage.off);
    if (failed != null) throw const OnlineException(OnlineProblem.service);
  }

  Future<void> _stopFollowingAndEngine() async {
    final PhoneEngine? engine = _engine;
    final StreamSubscription<OnlineState>? sub = _engineSub;
    _engineSub = null;
    if (sub != null) await sub.cancel();
    if (engine != null) {
      try {
        await engine.disableFollowing();
      } catch (_) {
        // Stopping the engine still leaves the data and its marks.
      }
    }
    // Signed out there is no engine, but changes are still being noted.
    await _db.customStatement('UPDATE sync_state SET following = 0');
    await _disposeEngine();
  }

  Future<void> _clearKeptCopy({bool includeTokens = true}) async {
    _epoch = null;
    _dataKey = null;
    _prepared = null;
    _joiningStored = false;
    try {
      if (includeTokens) await _store.delete(kOnlineTokensKey);
      await _store.delete(kOnlineEpochKey);
      await _store.delete(kOnlineDataKeyKey);
      await _store.delete(kOnlinePreparedKey);
      await _store.delete(kOnlineJoiningKey);
      await _store.delete(kOnlineEmailKey);
      await _store.delete(kOnlineUserIdKey);
    } catch (_) {
      // The in-memory copy is already gone.
    }
  }

  // -------------------------------------------------------------------
  // Background sync

  /// One pass for the background isolate. Does nothing when this phone is
  /// off or signed out, and never throws out of a caller that catches.
  Future<void> syncInBackground() async {
    await _ensureLoaded();
    if (_disposed || _storageFailed) return;
    await retrySignOut();
    final OnlineTokens? tokens = await _tokenStore.read();
    if (tokens == null) {
      if (_epoch != null && _dataKey != null && !_copyKept) {
        _signedOut = true;
      }
      return;
    }
    _userId ??= tokens.userId;
    _email ??= tokens.email;
    if (_joiningStored && _epoch != null && _dataKey != null) {
      final PhoneEngine engine = await _createEngine(_epoch!, _dataKey!);
      await engine.start();
      await engine.join(replace: _joiningReplace);
      return;
    }
    if (_prepared != null) {
      final PreparedCopy prepared = _prepared!;
      final PhoneEngine engine = await _createEngine(
        _epoch ?? 0,
        _dataKey ?? _placeholderKey(),
        prepared: prepared,
      );
      await engine.start();
      await engine.carryOn(onProgress: (_) {});
      if (prepared.move == OnlineMove.newPassphrase) {
        await _signOutOthers();
      }
      return;
    }
    if (_epoch == null || _dataKey == null) return;
    if (!await _isFollowing()) return;
    final PhoneEngine engine = await _createEngine(_epoch!, _dataKey!);
    await engine.start();
    await engine.resume();
  }

  // -------------------------------------------------------------------
  // The keeper the engine calls

  Future<void> _preparedSaved(PreparedCopy copy) async {
    await _store.write(kOnlinePreparedKey, copy.encode());
    _prepared = copy;
  }

  Future<void> _copyLive(int epoch, List<int> dataKey) async {
    await _store.write(kOnlineEpochKey, '$epoch');
    await _store.write(kOnlineDataKeyKey, b64url(dataKey));
    await _store.delete(kOnlinePreparedKey);
    _epoch = epoch;
    _dataKey = List<int>.of(dataKey);
    _prepared = null;
  }
}

final class _PhoneKeeper implements OnlineKeeper {
  _PhoneKeeper(this._owner);

  final PhoneOnlineAccount _owner;

  @override
  Future<void> copyPrepared(PreparedCopy copy) => _owner._preparedSaved(copy);

  @override
  Future<void> copyLive(int epoch, List<int> dataKey) =>
      _owner._copyLive(epoch, dataKey);
}
