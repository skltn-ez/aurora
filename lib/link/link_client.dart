/// The browser side of "Use on your computer": pairs with the phone, keeps
/// one live socket with automatic retries and gives the app a fresh session
/// over the phone's own database and AI agent.
library;

// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_codec.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/link/remote_ai.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/remote.dart';
import 'package:http/http.dart' as http;
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'src/ws_connect_io.dart'
    if (dart.library.js_interop) 'src/ws_connect_web.dart';

/// Keeps the pairing token between page loads. The browser app uses
/// localStorage; tests keep it in a map.
abstract interface class LinkMemory {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> clearToken();
}

/// One live connection: the phone's database and its AI agent. A new one is
/// made after every reconnect.
final class LinkSession {
  const LinkSession({
    required this.database,
    required this.ai,
    required this.calendars,
  });

  /// Connect an `AuroraDatabase` to this. It has no data of its own and
  /// never runs migrations.
  final DatabaseConnection database;
  final RemoteAi ai;
  final Future<List<LinkCalendar>> Function() calendars;
}

final class LinkRemoteFailure implements Exception {
  const LinkRemoteFailure();
}

final class LinkClient implements BrowserLink {
  LinkClient({
    required this.base,
    required this.version,
    required this.memory,
    DateTime Function()? clock,
    http.Client? httpClient,
    WebSocketChannel Function(Uri, List<String>)? connectSocket,
    List<Duration> retryDelays = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ],
    this.pulse = const Duration(seconds: 5),
    this.pulseLimit = const Duration(seconds: 8),
    this.onVersionMismatch,
  }) : _clock = clock ?? DateTime.now,
       _http = httpClient ?? http.Client(),
       _connectSocket = connectSocket ?? connectLinkSocket,
       _retryDelays = retryDelays;

  final Uri base;
  final String version;
  final LinkMemory memory;
  final void Function()? onVersionMismatch;

  /// How often the phone is asked for a sign of life, and how long it may
  /// take to answer before the link counts as lost.
  final Duration pulse;
  final Duration pulseLimit;

  final DateTime Function() _clock;
  final http.Client _http;
  final WebSocketChannel Function(Uri, List<String>) _connectSocket;
  final List<Duration> _retryDelays;

  BrowserLinkState _state = const BrowserLinkState(BrowserLinkStage.code);
  final StreamController<BrowserLinkState> _stateChanges =
      StreamController<BrowserLinkState>.broadcast();

  LinkSession? _session;
  final StreamController<LinkSession?> _sessionChanges =
      StreamController<LinkSession?>.broadcast();

  _LinkConnection? _connection;
  final Set<_LinkConnection> _handled = <_LinkConnection>{};
  Timer? _retryTimer;
  int _retryIndex = 0;
  bool _connecting = false;
  bool _attempting = false;
  bool _stopped = false;
  DateTime? _lastSynced;

  @override
  BrowserLinkState get state => _state;

  LinkSession? get session => _session;

  @override
  Stream<BrowserLinkState> watch() async* {
    yield _state;
    yield* _stateChanges.stream;
  }

  /// The current session, then every new one and null when the link drops.
  Stream<LinkSession?> watchSession() async* {
    yield _session;
    yield* _sessionChanges.stream;
  }

  Uri get _pairUri => base.replace(path: '/link/pair', query: null);

  Uri get _liveUri => base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '/link/live',
    query: null,
  );

  @override
  Future<void> connect(String code) async {
    if (_connecting) return;
    _connecting = true;
    _stopped = false;
    _retryTimer?.cancel();
    _retryIndex = 0;
    _emit(const BrowserLinkState(BrowserLinkStage.connecting));
    try {
      final Map<String, String> headers = <String, String>{
        'Content-Type': 'application/json',
      };
      final String? origin = linkOriginHeader(base);
      if (origin != null) headers['Origin'] = origin;
      final http.Response response = await _http.post(
        _pairUri,
        headers: headers,
        body: jsonEncode(<String, Object?>{
          'code': code,
          'agent': linkUserAgent(),
        }),
      );
      if (response.statusCode == 200) {
        final Object? decoded = jsonDecode(response.body);
        final Object? token = decoded is Map ? decoded['token'] : null;
        if (token is! String) {
          _emit(const BrowserLinkState(BrowserLinkStage.lost));
          return;
        }
        await memory.writeToken(token);
        await _start(token);
        return;
      }
      if (response.statusCode == 403) {
        _emit(const BrowserLinkState(BrowserLinkStage.wrongCode));
        return;
      }
      if (response.statusCode == 429) {
        final Object? decoded = jsonDecode(response.body);
        final int seconds = decoded is Map && decoded['seconds'] is num
            ? (decoded['seconds'] as num).toInt()
            : 30;
        _emit(BrowserLinkState(BrowserLinkStage.wait, waitSeconds: seconds));
        return;
      }
      _emit(const BrowserLinkState(BrowserLinkStage.lost));
    } catch (_) {
      _emit(const BrowserLinkState(BrowserLinkStage.lost));
    } finally {
      _connecting = false;
    }
  }

  @override
  Future<void> retry() async {
    _retryTimer?.cancel();
    final String? token = await memory.readToken();
    if (token == null || token.isEmpty) {
      _stopped = false;
      _emit(const BrowserLinkState(BrowserLinkStage.code));
      return;
    }
    if (_attempting || _connection != null) return;
    _stopped = false;
    await _reconnect(token);
  }

  @override
  Future<void> disconnect() async {
    _retryTimer?.cancel();
    _stopped = true;
    final _LinkConnection? connection = _connection;
    // Let go first: the phone closes the socket itself, and that must not
    // look like being turned off or start a retry.
    _connection = null;
    if (connection != null) {
      try {
        await connection
            .call('disconnect', const <String, Object?>{})
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    await connection?.close();
    await memory.clearToken();
    _clearSession();
    _emit(const BrowserLinkState(BrowserLinkStage.code));
  }

  Future<void> _reconnect(String token) async {
    if (_attempting || _stopped) return;
    _attempting = true;
    _emit(
      BrowserLinkState(
        BrowserLinkStage.lost,
        lastSynced: _lastSynced,
        trying: true,
      ),
    );
    try {
      await _start(token);
    } finally {
      _attempting = false;
    }
  }

  /// Whether the phone says it doesn't know this computer. Asked first,
  /// because a page isn't told why a socket was refused.
  Future<bool> _isForgotten(String token) async {
    final String? origin = linkOriginHeader(base);
    final http.Response response = await _http
        .post(
          base.replace(path: '/link/check', query: null),
          headers: <String, String>{
            'Authorization': 'Bearer $token',
            'Origin': ?origin,
          },
        )
        .timeout(const Duration(seconds: 8));
    return response.statusCode == 401;
  }

  Future<void> _start(String token) async {
    late final _LinkConnection connection;
    connection = _LinkConnection(
      connectSocket: _connectSocket,
      wsUri: _liveUri,
      pulse: pulse,
      pulseLimit: pulseLimit,
      onClosed: (int? code) => _onConnectionClosed(connection, code),
    );
    _connection = connection;
    try {
      if (await _isForgotten(token)) {
        _onConnectionClosed(connection, 4401);
        return;
      }
      if (!identical(_connection, connection)) return;
      await connection.open(version, token);
      final DatabaseConnection database = await connectToRemoteAndInitialize(
        connection.driftChannel,
        serialize: true,
      );
      if (!identical(_connection, connection)) {
        await connection.close();
        return;
      }
      final RemoteAi ai = RemoteAi(connection);
      final LinkSession session = LinkSession(
        database: database,
        ai: ai,
        calendars: () async {
          final Object? result = await connection.call(
            'calendars',
            const <String, Object?>{},
          );
          if (result is! List) return const <LinkCalendar>[];
          return <LinkCalendar>[
            for (final Object? item in result)
              LinkCalendar.fromJson((item as Map).cast<String, Object?>()),
          ];
        },
      );
      _session = session;
      _retryIndex = 0;
      _lastSynced = _clock();
      if (!_sessionChanges.isClosed) _sessionChanges.add(session);
      _emit(
        BrowserLinkState(BrowserLinkStage.connected, lastSynced: _lastSynced),
      );
    } catch (_) {
      // Closing reports the loss, which sets the state and the next try. Say
      // it here too: a close that hangs must not leave the page waiting.
      _onConnectionClosed(connection, connection.closeCode);
      await connection.close();
    }
  }

  void _onConnectionClosed(_LinkConnection connection, int? code) {
    if (!_handled.add(connection)) return;
    if (!identical(_connection, connection)) return;
    _connection = null;
    _clearSession();

    if (code == 4401 || code == 4410) {
      _stopped = true;
      unawaited(memory.clearToken());
      _emit(BrowserLinkState(BrowserLinkStage.off, lastSynced: _lastSynced));
      return;
    }
    if (code == 4406) {
      _stopped = true;
      _emit(BrowserLinkState(BrowserLinkStage.lost, lastSynced: _lastSynced));
      onVersionMismatch?.call();
      return;
    }
    _emit(BrowserLinkState(BrowserLinkStage.lost, lastSynced: _lastSynced));
    if (!_stopped) _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_stopped) return;
    _retryTimer?.cancel();
    final Duration delay =
        _retryDelays[math.min(_retryIndex, _retryDelays.length - 1)];
    _retryIndex++;
    _retryTimer = Timer(delay, () {
      unawaited(() async {
        if (_stopped) return;
        final String? token = await memory.readToken();
        if (token == null || token.isEmpty) {
          _emit(const BrowserLinkState(BrowserLinkStage.code));
          return;
        }
        await _reconnect(token);
      }());
    });
  }

  void _clearSession() {
    if (_session == null) return;
    _session = null;
    if (!_sessionChanges.isClosed) _sessionChanges.add(null);
  }

  void _emit(BrowserLinkState next) {
    final BrowserLinkState before = _state;
    _state = next;
    if (before.stage == next.stage &&
        before.waitSeconds == next.waitSeconds &&
        before.trying == next.trying &&
        before.lastSynced == next.lastSynced) {
      return;
    }
    if (!_stateChanges.isClosed) _stateChanges.add(next);
  }
}

final class _LinkConnection implements LinkCaller {
  _LinkConnection({
    required this.connectSocket,
    required this.wsUri,
    required this.pulse,
    required this.pulseLimit,
    required this.onClosed,
  });

  final WebSocketChannel Function(Uri, List<String>) connectSocket;
  final Uri wsUri;
  final Duration pulse;
  final Duration pulseLimit;
  final void Function(int? closeCode) onClosed;

  WebSocketChannel? _socket;
  final Completer<void> _hello = Completer<void>();
  final StreamController<Object?> _fromServer = StreamController<Object?>();
  StreamController<Object?>? _fromDrift;
  StreamSubscription<Object?>? _driftSub;
  StreamSubscription<dynamic>? _socketSub;
  StreamChannel<Object?>? _channel;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};
  int _nextId = 1;
  bool _closed = false;
  bool _notified = false;
  int? _closeCode;

  int? get closeCode => _closeCode;

  /// A browser is not told when the Wi-Fi goes: it would show a live page
  /// for minutes. So ask the phone for a sign of life every few seconds.
  Timer? _pulse;
  Timer? _pulseLimit;

  void _startPulse() {
    _pulse = Timer.periodic(pulse, (_) {
      if (_closed || _pulseLimit != null) return;
      try {
        _send(const <String, Object?>{'ping': 1});
      } catch (_) {
        return;
      }
      _pulseLimit = Timer(pulseLimit, () {
        _finish(null);
        unawaited(_socket?.sink.close().catchError((Object _) {}));
      });
    });
  }

  void _stopPulse() {
    _pulse?.cancel();
    _pulse = null;
    _pulseLimit?.cancel();
    _pulseLimit = null;
  }

  StreamChannel<Object?> get driftChannel => _channel!;

  Future<void> open(String version, String token) async {
    // The socket can fail before anyone waits for the greeting.
    _hello.future.ignore();
    final WebSocketChannel socket = connectSocket(wsUri, <String>[
      kLinkProtocol,
      token,
    ]);
    _socket = socket;
    _socketSub = socket.stream.listen(
      _onData,
      onDone: () => _finish(socket.closeCode),
      onError: (Object _) => _finish(socket.closeCode),
    );
    await socket.ready;
    _send(<String, Object?>{'version': version});
    await _hello.future;

    final StreamController<Object?> fromDrift = StreamController<Object?>();
    _fromDrift = fromDrift;
    _driftSub = fromDrift.stream.listen((Object? message) {
      _send(<String, Object?>{'db': linkEncodeValue(message)});
    });
    _channel = StreamChannel<Object?>(_fromServer.stream, fromDrift.sink);
    _startPulse();
  }

  @override
  Future<Object?> call(
    String call,
    Map<String, Object?> args, {
    AiCancelToken? cancel,
  }) {
    if (_closed) return Future<Object?>.error(const LinkLost());
    final int id = _nextId++;
    final Completer<Object?> completer = Completer<Object?>();
    _pending[id] = completer;

    if (cancel != null) {
      if (cancel.isCancelled) {
        _pending.remove(id);
        return Future<Object?>.error(const LinkCancelled());
      }
      unawaited(
        cancel.abortTrigger.then((void _) {
          if (_pending.remove(id) == null) return;
          _send(<String, Object?>{'cancel': id});
          if (!completer.isCompleted) {
            completer.completeError(const LinkCancelled());
          }
        }),
      );
    }

    try {
      _send(<String, Object?>{'id': id, 'call': call, 'args': args});
    } catch (_) {
      _pending.remove(id);
      if (!completer.isCompleted) {
        completer.completeError(const LinkLost());
      }
    }
    return completer.future;
  }

  void _send(Map<String, Object?> message) {
    final WebSocketChannel? socket = _socket;
    if (socket == null || _closed) throw const LinkLost();
    socket.sink.add(jsonEncode(message));
  }

  Future<void> _onData(Object? raw) async {
    if (raw is! String) return;
    _pulseLimit?.cancel();
    _pulseLimit = null;
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final Map<String, Object?> m = decoded.cast<String, Object?>();
    if (m['ok'] == true) {
      if (!_hello.isCompleted) _hello.complete();
      return;
    }
    if (m.containsKey('db')) {
      try {
        _fromServer.add(linkDecodeValue(m['db']));
      } catch (_) {}
      return;
    }
    if (m['id'] is num) {
      final int id = (m['id'] as num).toInt();
      final Completer<Object?>? completer = _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      if (m.containsKey('error')) {
        completer.completeError(const LinkRemoteFailure());
      } else {
        completer.complete(m['result']);
      }
    }
  }

  void _finish(int? code) {
    _stopPulse();
    _closed = true;
    _closeCode = code;
    _failPending();
    if (!_hello.isCompleted) {
      _hello.completeError(const LinkLost());
    }
    if (!_fromServer.isClosed) unawaited(_fromServer.close());
    if (_fromDrift != null && !_fromDrift!.isClosed) {
      unawaited(_fromDrift!.close());
    }
    unawaited(_driftSub?.cancel());
    unawaited(_socketSub?.cancel());
    if (!_notified) {
      _notified = true;
      onClosed(code);
    }
  }

  void _failPending() {
    final List<Completer<Object?>> waiting = _pending.values.toList();
    _pending.clear();
    for (final Completer<Object?> completer in waiting) {
      if (!completer.isCompleted) completer.completeError(const LinkLost());
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _stopPulse();
    _closed = true;
    _failPending();
    if (!_hello.isCompleted) {
      _hello.completeError(const LinkLost());
    }
    if (!_fromServer.isClosed) unawaited(_fromServer.close());
    if (_fromDrift != null && !_fromDrift!.isClosed) {
      unawaited(_fromDrift!.close());
    }
    await _driftSub?.cancel();
    final WebSocketChannel? socket = _socket;
    try {
      await socket?.sink.close();
    } catch (_) {}
    if (!_notified) {
      _notified = true;
      onClosed(_closeCode);
    }
  }
}
