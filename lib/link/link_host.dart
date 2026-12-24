/// The phone side of "Use on your computer": serves the browser app, checks
/// the six digit code, keeps connected computers and relays the very same
/// database, AI agent and calendars over one WebSocket.
///
/// Everything about the link lives in memory only. Turning it off forgets all
/// codes, tokens and computers and never touches the phone's database.
library;

// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:aurora/agent/remote/src/ai_agent.dart';
import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/data/aurora_database.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_codec.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/remote.dart';
// Drift exposes notification dispatch with its internal payload type.
// ignore: implementation_imports
import 'package:drift/src/remote/protocol.dart' show NotifyTablesUpdated;
import 'package:stream_channel/stream_channel.dart';

/// What the phone can tell the browser about AI. The phone's real
/// [RemoteAgent] implements [AiAgent]; the link only forwards to it.
typedef LinkAi = AiAgent;

/// Finds the private IPv4 addresses this phone can be reached at, best first.
typedef AddressFinder = Future<List<String>> Function();

/// Reads one file of the browser build. Null when there is no such file.
typedef AssetLoader = Future<({List<int> bytes, String type})?> Function(
  String path,
);

const int _kLinkMaxSockets = 8;

/// 16 MB, as bytes of UTF-8 text.
const int _kLinkMaxMessage = 16 * 1024 * 1024;

const int _kLinkMaxPairBody = 2048;

const int _kWrongBeforePause = 5;

const Duration _kWifiLookup = Duration(seconds: 5);

const Duration _kFirstMessage = Duration(seconds: 5);

const Duration _kFirstPause = Duration(seconds: 30);

const Duration _kMaxPause = Duration(minutes: 15);

final class LinkHost implements ComputerLink {
  LinkHost({
    required this.db,
    required this.loadAsset,
    required this.version,
    required this.ai,
    required this.calendars,
    required this.idleOff,
    DateTime Function()? clock,
    Random? random,
    AddressFinder? addresses,
    this.allowLoopbackHost = false,
    Duration tick = const Duration(milliseconds: 500),
    Duration wifiEvery = _kWifiLookup,
    Duration firstMessageTimeout = _kFirstMessage,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure(),
       _addresses = addresses ?? findLinkAddresses,
       _tick = tick,
       _wifiEvery = wifiEvery,
       _firstMessageTimeout = firstMessageTimeout;

  final AuroraDatabase db;
  final AssetLoader loadAsset;
  final String version;
  final LinkAi ai;
  final Future<List<LinkCalendar>> Function() calendars;

  /// The "Turn off by itself" setting, read when the idle time has passed.
  final Future<bool> Function() idleOff;

  final DateTime Function() _clock;
  final Random _random;
  final AddressFinder _addresses;
  final Duration _tick;
  final Duration _wifiEvery;
  final Duration _firstMessageTimeout;

  /// Tests connect over 127.0.0.1: the Host header check also accepts
  /// 127.0.0.1 and localhost with the right port when this is set.
  final bool allowLoopbackHost;

  final StreamController<ComputerLinkState> _changes =
      StreamController<ComputerLinkState>.broadcast();

  ComputerLinkState _state = const ComputerLinkState();
  HttpServer? _server;
  int _port = 0;
  String? _address;
  String? get _shownAddress => _address == null ? null : '$_address:$_port';
  DateTime? _lastAddressLookup;
  String? _code;
  DateTime? _codeIssued;
  int _wrongTries = 0;
  int _pauseCount = 0;
  DateTime? _pauseUntil;
  DateTime? _idleSince;
  Timer? _ticker;

  DriftServer? _driftServer;
  StreamSubscription<NotifyTablesUpdated>? _fromClients;
  StreamSubscription<Set<TableUpdate>>? _fromPhone;

  final Map<String, Future<_Page?>> _pages = <String, Future<_Page?>>{};
  final Map<String, _Computer> _computers = <String, _Computer>{};
  final Map<String, _Computer> _byToken = <String, _Computer>{};
  final Set<_Connection> _connections = <_Connection>{};

  /// Sockets that are open but have not said hello yet.
  int _waitingSockets = 0;

  @override
  ComputerLinkState get state => _state;

  /// The port the server is bound to while the link is on, zero otherwise.
  int get boundPort => _port;

  @override
  Stream<ComputerLinkState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  @override
  Future<void> turnOn() async {
    if (_state.on || _state.starting) return;
    _emit(
      ComputerLinkState(
        on: _state.on,
        starting: true,
        address: _state.address,
        code: _state.code,
        computers: _state.computers,
        problem: null,
      ),
    );

    try {
      await db.executor.ensureOpen(db);
    } catch (_) {
      _emit(
        const ComputerLinkState(
          on: false,
          starting: false,
          problem: LinkProblem.failed,
        ),
      );
      return;
    }

    HttpServer? bound;
    LinkProblem problem = LinkProblem.portTaken;
    for (var i = 0; i < kLinkPortTries; i++) {
      try {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, kLinkPort + i);
        _port = kLinkPort + i;
        break;
      } on SocketException {
        continue;
      } catch (_) {
        problem = LinkProblem.failed;
        break;
      }
    }
    if (bound == null) {
      _emit(
        ComputerLinkState(
          on: false,
          starting: false,
          address: null,
          code: null,
          computers: const <LinkedComputer>[],
          problem: problem,
        ),
      );
      return;
    }

    _server = bound;
    bound.listen((HttpRequest request) {
      unawaited(_handleHttp(request));
    }, onError: (Object _) {});

    _wrongTries = 0;
    _pauseCount = 0;
    _pauseUntil = null;
    _code = _newCode();
    _codeIssued = _clock();
    _idleSince = _clock();
    await _lookupAddress();
    _emit(
      ComputerLinkState(
        on: true,
        starting: false,
        address: _shownAddress,
        code: _code,
        computers: const <LinkedComputer>[],
        problem: _address == null ? LinkProblem.noWifi : null,
      ),
    );
    _startRelays();
    _ticker?.cancel();
    _ticker = Timer.periodic(_tick, (_) => unawaited(_tickOnce()));
  }

  @override
  Future<void> turnOff() async {
    _ticker?.cancel();
    _ticker = null;

    _fromClients?.cancel();
    _fromClients = null;
    _fromPhone?.cancel();
    _fromPhone = null;

    final List<_Connection> open = _connections.toList();
    _connections.clear();
    for (final connection in open) {
      connection.close(4410);
    }

    final DriftServer? driftServer = _driftServer;
    _driftServer = null;
    if (driftServer != null) {
      try {
        await driftServer.shutdown();
      } catch (_) {}
    }

    final HttpServer? server = _server;
    _server = null;
    _port = 0;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }

    _pages.clear();
    _computers.clear();
    _byToken.clear();
    _code = null;
    _codeIssued = null;
    _address = null;
    _lastAddressLookup = null;
    _wrongTries = 0;
    _pauseCount = 0;
    _pauseUntil = null;
    _idleSince = null;

    _emit(const ComputerLinkState());
  }

  /// Drops every live socket as if the Wi-Fi went away. Test helper only:
  /// codes, tokens and computers are kept, so the clients reconnect.
  Future<void> dropConnectionsForTest() async {
    final List<_Connection> open = _connections.toList();
    _connections.clear();
    for (final connection in open) {
      connection.close(1001);
    }
  }

  @override
  Future<void> remove(String computerId) async {
    final _Computer? computer = _computers.remove(computerId);
    if (computer == null) return;
    _byToken.remove(computer.token);
    final List<_Connection> mine = [
      for (final c in _connections)
        if (c.computerId == computerId) c,
    ];
    _connections.removeWhere((c) => c.computerId == computerId);
    for (final connection in mine) {
      connection.close(4401);
    }
    try {
      await db.dropForeignParts();
    } catch (_) {
      // It is done again the next time Aurora opens.
    }
    _touchIdle();
    _emitComputers();
  }

  // -------------------------------------------------------------------------
  // Codes, tokens and idle

  String _newCode() {
    final int n = _random.nextInt(1000000);
    return n.toString().padLeft(6, '0');
  }

  void _rotateCode() {
    _code = _newCode();
    _codeIssued = _clock();
  }

  void _expireCodeIfNeeded() {
    if (_code == null || _codeIssued == null) return;
    if (_clock().difference(_codeIssued!) < kLinkCodeLife) return;
    _rotateCode();
    _wrongTries = 0;
    if (!_changes.isClosed) _emitComputers();
  }

  Duration _pauseFor(int count) {
    final int seconds =
        _kFirstPause.inSeconds * (1 << (count - 1).clamp(0, 10));
    final Duration wanted = Duration(seconds: seconds);
    return wanted > _kMaxPause ? _kMaxPause : wanted;
  }

  int _pauseSecondsLeft() {
    final DateTime? until = _pauseUntil;
    if (until == null) return 0;
    final Duration left = until.difference(_clock());
    if (left <= Duration.zero) return 0;
    return (left.inMilliseconds / 1000).ceil();
  }

  void _registerWrong() {
    _wrongTries++;
    if (_wrongTries < _kWrongBeforePause) return;
    _wrongTries = 0;
    _pauseCount++;
    _pauseUntil = _clock().add(_pauseFor(_pauseCount));
    _rotateCode();
  }

  bool _codeMatches(String guess) {
    final String? code = _code;
    if (code == null) return false;
    final String safe = guess.length == 6 ? guess : '000000';
    int diff = guess.length == 6 ? 0 : 1;
    for (var i = 0; i < 6; i++) {
      diff |= safe.codeUnitAt(i) ^ code.codeUnitAt(i);
    }
    return diff == 0;
  }

  String _newToken() {
    final List<int> bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String _newComputerId() {
    final List<int> bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// The last computer closed: the idle clock starts again from now.
  void _touchIdle() {
    final bool anyOpen = _computers.values.any((c) => c.open);
    _idleSince = anyOpen ? null : _clock();
  }

  Future<void> _tickOnce() async {
    if (!_state.on) return;
    _expireCodeIfNeeded();

    final DateTime now = _clock();
    if (_lastAddressLookup == null ||
        now.difference(_lastAddressLookup!) >= _wifiEvery) {
      final String? before = _address;
      await _lookupAddress();
      if (before != _address) {
        _emit(
          ComputerLinkState(
            on: _state.on,
            starting: false,
            address: _shownAddress,
            code: _code,
            computers: _state.computers,
            problem: _address == null ? LinkProblem.noWifi : null,
          ),
        );
      }
    }

    final DateTime? since = _idleSince;
    if (since == null) return;
    if (now.difference(since) < kLinkIdleLimit) return;
    bool off = false;
    try {
      off = await idleOff();
    } catch (_) {
      off = false;
    }
    if (off && _state.on) {
      await turnOff();
    }
  }

  Future<void> _lookupAddress() async {
    _lastAddressLookup = _clock();
    try {
      final List<String> found = await _addresses();
      _address = found.isEmpty ? null : found.first;
    } catch (_) {
      _address = null;
    }
  }

  void _emit(ComputerLinkState next) {
    final ComputerLinkState before = _state;
    _state = next;
    if (before.on == next.on &&
        before.starting == next.starting &&
        before.address == next.address &&
        before.code == next.code &&
        before.problem == next.problem &&
        _sameComputers(before.computers, next.computers)) {
      return;
    }
    if (!_changes.isClosed) _changes.add(next);
  }

  bool _sameComputers(List<LinkedComputer> a, List<LinkedComputer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name != b[i].name ||
          a[i].open != b[i].open) {
        return false;
      }
    }
    return true;
  }

  void _emitComputers() {
    _emit(
      ComputerLinkState(
        on: _state.on,
        starting: _state.starting,
        address: _state.address,
        code: _code,
        computers: <LinkedComputer>[
          for (final c in _computers.values)
            LinkedComputer(id: c.id, name: c.name, open: c.open),
        ],
        problem: _state.problem,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // The database over the link

  void _startRelays() {
    final DriftServer driftServer = DriftServer(
      _LinkExecutor(this),
      allowRemoteShutdown: false,
      closeConnectionAfterShutdown: false,
    );
    _driftServer = driftServer;
    _fromClients = driftServer.tableUpdateNotifications.listen((
      NotifyTablesUpdated update,
    ) {
      try {
        db.notifyUpdates(update.updates.toSet());
      } catch (_) {}
    });
    _fromPhone = db.tableUpdates().listen((Set<TableUpdate> updates) {
      if (updates.isEmpty) return;
      try {
        driftServer.dispatchTableUpdateNotification(
          NotifyTablesUpdated(updates.toList()),
        );
      } catch (_) {}
    });
  }

  // -------------------------------------------------------------------------
  // HTTP

  Future<void> _handleHttp(HttpRequest request) async {
    try {
      final String host = request.headers.value(HttpHeaders.hostHeader) ?? '';
      if (!_hostOk(host)) {
        await _reply(request, HttpStatus.misdirectedRequest, host: null);
        return;
      }
      final String path = request.uri.path;

      if (path == '/link/pair') {
        if (request.method != 'POST') {
          await _reply(
            request,
            HttpStatus.methodNotAllowed,
            host: host,
            json: const <String, Object?>{'error': 'method'},
          );
          return;
        }
        await _handlePair(request, host);
        return;
      }

      if (path == '/link/check') {
        if (request.method != 'POST') {
          await _reply(
            request,
            HttpStatus.methodNotAllowed,
            host: host,
            json: const <String, Object?>{'error': 'method'},
          );
          return;
        }
        await _handleCheck(request, host);
        return;
      }

      if (path == '/link/live') {
        if (request.method != 'GET') {
          await _reply(
            request,
            HttpStatus.methodNotAllowed,
            host: host,
            json: const <String, Object?>{'error': 'method'},
          );
          return;
        }
        await _handleSocket(request, host);
        return;
      }

      if (request.method != 'GET' && request.method != 'HEAD') {
        await _reply(request, HttpStatus.methodNotAllowed, host: host);
        return;
      }
      await _serveAsset(request, host);
    } catch (_) {
      try {
        await _reply(request, HttpStatus.internalServerError, host: null);
      } catch (_) {}
    }
  }

  bool _hostOk(String host) {
    final String? address = _address;
    if (address != null && host == '$address:$_port') return true;
    if (allowLoopbackHost &&
        (host == '127.0.0.1:$_port' || host == 'localhost:$_port')) {
      return true;
    }
    return false;
  }

  String? _authorityFor(String? host) {
    if (host != null) return host;
    final String? address = _address;
    return address == null ? null : '$address:$_port';
  }

  void _securityHeaders(HttpHeaders headers, String? authority) {
    headers.set('X-Content-Type-Options', 'nosniff');
    headers.set('X-Frame-Options', 'DENY');
    headers.set('Referrer-Policy', 'no-referrer');
    headers.set('Cross-Origin-Resource-Policy', 'same-origin');
    final String connect = authority == null
        ? "'self'"
        : "'self' ws://$authority";
    headers.set(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; "
          "style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; "
          "font-src 'self' data:; connect-src $connect; frame-ancestors 'none'; "
          "base-uri 'self'",
    );
  }

  Future<void> _reply(
    HttpRequest request,
    int status, {
    String? host,
    Object? json,
    bool head = false,
  }) async {
    final HttpResponse response = request.response;
    response.statusCode = status;
    _securityHeaders(response.headers, _authorityFor(host));
    if (json != null) {
      final List<int> body = utf8.encode(jsonEncode(json));
      response.headers.contentType = ContentType.json;
      response.headers.contentLength = body.length;
      if (!head) response.add(body);
    } else {
      response.headers.contentLength = 0;
    }
    await response.close();
  }

  Future<void> _serveAsset(HttpRequest request, String host) async {
    final bool isHead = request.method == 'HEAD';

    // No path tricks: no dot segments, no encoded characters, no backslashes.
    final String rawPath = request.uri.toString().split('?').first;
    if (rawPath.contains('%') ||
        rawPath.contains(r'\') ||
        rawPath.contains('..') ||
        rawPath.contains('//')) {
      await _reply(request, HttpStatus.notFound, host: host, head: isHead);
      return;
    }

    final String path = request.uri.path;
    String name;
    if (path == '/') {
      name = 'index.html';
    } else if (RegExp(r'^(/[A-Za-z0-9_-][A-Za-z0-9._-]*)+$').hasMatch(path)) {
      name = path.substring(1);
    } else {
      await _reply(request, HttpStatus.notFound, host: host, head: isHead);
      return;
    }

    // Packed once and kept while the link is on: the big files take a phone
    // a moment, and every browser asks for the same ones.
    _Page? page;
    try {
      page = await (_pages[name] ??= _preparePage(name));
    } finally {
      if (page == null) unawaited(_pages.remove(name));
    }
    if (page == null) {
      await _reply(request, HttpStatus.notFound, host: host, head: isHead);
      return;
    }

    final HttpResponse response = request.response;
    response.statusCode = HttpStatus.ok;
    _securityHeaders(response.headers, _authorityFor(host));
    response.headers.set('ETag', page.etag);
    response.headers.set('Cache-Control', 'no-cache');
    response.headers.set(HttpHeaders.contentTypeHeader, page.type);

    if (request.headers.value(HttpHeaders.ifNoneMatchHeader) == page.etag) {
      response.statusCode = HttpStatus.notModified;
      await response.close();
      return;
    }

    final String accept =
        request.headers.value(HttpHeaders.acceptEncodingHeader) ?? '';
    final Uint8List? zipped = accept.toLowerCase().contains('gzip')
        ? page.zipped
        : null;
    final Uint8List body = zipped ?? page.bytes;
    if (page.zipped != null) {
      response.headers.set(HttpHeaders.varyHeader, 'Accept-Encoding');
    }
    if (zipped != null) {
      response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
    }
    response.headers.contentLength = body.length;
    if (!isHead) response.add(body);
    await response.close();
  }

  Future<_Page?> _preparePage(String name) async {
    final ({List<int> bytes, String type})? asset = await loadAsset(name);
    if (asset == null) return null;
    final Uint8List bytes = Uint8List.fromList(asset.bytes);
    final String type = asset.type.split(';').first.trim().toLowerCase();
    const Set<String> zip = <String>{
      'application/javascript',
      'text/javascript',
      'application/json',
      'application/wasm',
      'text/html',
    };
    return _Page(
      bytes: bytes,
      zipped: zip.contains(type)
          ? Uint8List.fromList(gzip.encode(bytes))
          : null,
      type: asset.type,
      etag: '"$version-${sha256.convert(bytes)}"',
    );
  }

  Future<void> _handlePair(HttpRequest request, String host) async {
    final String origin = request.headers.value('origin') ?? '';
    if (origin != 'http://$host') {
      await _reply(
        request,
        HttpStatus.forbidden,
        host: host,
        json: const <String, Object?>{'error': 'origin'},
      );
      return;
    }

    final List<int> body = <int>[];
    bool tooLarge = false;
    int read = 0;
    await for (final List<int> chunk in request) {
      read += chunk.length;
      if (read <= _kLinkMaxPairBody) {
        body.addAll(chunk);
        continue;
      }
      // Read a little more than needed: closing on unread data can cut the
      // answer off.
      tooLarge = true;
      if (read > 32 * _kLinkMaxPairBody) break;
    }
    if (tooLarge) {
      await _reply(
        request,
        HttpStatus.requestEntityTooLarge,
        host: host,
        json: const <String, Object?>{'error': 'large'},
      );
      return;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(body));
    } catch (_) {
      decoded = null;
    }
    final Map<String, Object?>? map = decoded is Map
        ? decoded.cast<String, Object?>()
        : null;
    if (map == null) {
      await _reply(
        request,
        HttpStatus.badRequest,
        host: host,
        json: const <String, Object?>{'error': 'body'},
      );
      return;
    }

    final int wait = _pauseSecondsLeft();
    if (wait > 0) {
      await _reply(
        request,
        429,
        host: host,
        json: <String, Object?>{'error': 'wait', 'seconds': wait},
      );
      return;
    }
    if (_pauseUntil != null) _pauseUntil = null;

    _expireCodeIfNeeded();

    final String code = map['code'] is String ? map['code']! as String : '';
    if (!_codeMatches(code)) {
      _registerWrong();
      await _reply(
        request,
        HttpStatus.forbidden,
        host: host,
        json: const <String, Object?>{'error': 'code'},
      );
      return;
    }

    _wrongTries = 0;
    _pauseCount = 0;
    _pauseUntil = null;
    _rotateCode();

    final String sentAgent = map['agent'] is String
        ? map['agent']! as String
        : '';
    final String agentText = sentAgent.isNotEmpty
        ? sentAgent
        : request.headers.value(HttpHeaders.userAgentHeader) ?? '';
    final _Computer computer = _Computer(
      id: _newComputerId(),
      name: friendlyAgent(agentText),
      token: _newToken(),
    );
    _computers[computer.id] = computer;
    _byToken[computer.token] = computer;
    _emitComputers();

    await _reply(
      request,
      HttpStatus.ok,
      host: host,
      json: <String, Object?>{'token': computer.token},
    );
  }

  /// The computer's token, sent as one of the socket's protocols: a page can't
  /// give a socket any other header. The other one is what is answered.
  (String?, String?) _socketToken(HttpRequest request) {
    final List<String> offered = <String>[
      for (final String line
          in request.headers['sec-websocket-protocol'] ?? const <String>[])
        for (final String part in line.split(',')) part.trim(),
    ];
    if (offered.length != 2 || offered.first != kLinkProtocol) {
      return (null, null);
    }
    return (offered.last, offered.first);
  }

  /// Tells a page why its socket would be refused. A page only learns that
  /// a socket failed, not the reason.
  Future<void> _handleCheck(HttpRequest request, String host) async {
    final String origin = request.headers.value('origin') ?? '';
    final String sent =
        request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final bool known =
        sent.startsWith('Bearer ') &&
        _byToken.containsKey(sent.substring('Bearer '.length));
    await _reply(
      request,
      origin != 'http://$host'
          ? HttpStatus.forbidden
          : known
          ? HttpStatus.ok
          : HttpStatus.unauthorized,
      host: host,
      json: const <String, Object?>{},
    );
  }

  Future<void> _handleSocket(HttpRequest request, String host) async {
    final String origin = request.headers.value('origin') ?? '';
    if (origin != 'http://$host') {
      await _reply(request, HttpStatus.forbidden, host: host);
      return;
    }
    // Only a connected computer gets a socket: whoever holds one can make the
    // phone read messages of any size.
    final (String? token, String? protocol) = _socketToken(request);
    final _Computer? known = token == null ? null : _byToken[token];
    if (known == null) {
      await _reply(request, HttpStatus.unauthorized, host: host);
      return;
    }
    if (_connections.length + _waitingSockets >= _kLinkMaxSockets) {
      await _reply(request, HttpStatus.serviceUnavailable, host: host);
      return;
    }
    _waitingSockets++;
    bool waiting = true;
    void noLongerWaiting() {
      if (!waiting) return;
      waiting = false;
      _waitingSockets--;
    }

    final WebSocket socket;
    try {
      _securityHeaders(request.response.headers, _authorityFor(host));
      // Without compression: a small packed message could unpack to more
      // than the phone's memory.
      socket = await WebSocketTransformer.upgrade(
        request,
        protocolSelector: (_) => protocol!,
        compression: CompressionOptions.compressionOff,
      );
    } catch (_) {
      noLongerWaiting();
      return;
    }
    socket.pingInterval = const Duration(seconds: 5);

    final StreamIterator<dynamic> messages = StreamIterator<dynamic>(socket);
    _Connection? connection;
    _Computer? computer;
    StreamChannelController<Object?>? channel;
    int? closeCode;
    try {
      final bool hasFirst;
      try {
        hasFirst = await messages.moveNext().timeout(_firstMessageTimeout);
      } on TimeoutException {
        closeCode = 4401;
        return;
      }
      if (!hasFirst) {
        closeCode = 4401;
        return;
      }
      final Object? first = messages.current;
      if (first is! String) {
        closeCode = 4401;
        return;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(first);
      } catch (_) {
        closeCode = 4401;
        return;
      }
      final Map<String, Object?>? hello = decoded is Map
          ? decoded.cast<String, Object?>()
          : null;
      if (hello == null) {
        closeCode = 4401;
        return;
      }
      // Removed while the socket was opening.
      computer = _byToken[token];
      if (computer == null) {
        closeCode = 4401;
        return;
      }
      if (hello['version'] != version) {
        closeCode = 4406;
        return;
      }

      // One live socket per computer. A stale one is put aside, not forbidden.
      for (final _Connection old in _connections.toList()) {
        if (old.computerId == computer.id) {
          _connections.remove(old);
          old.close(1001);
        }
      }

      final _Connection created = _Connection(
        computerId: computer.id,
        socket: socket,
        send: (Map<String, Object?> message) {
          if (socket.readyState == WebSocket.open) {
            try {
              socket.add(jsonEncode(message));
            } catch (_) {}
          }
        },
      );
      connection = created;
      noLongerWaiting();
      _connections.add(created);
      computer.open = true;
      _idleSince = null;
      _emitComputers();

      created.send(<String, Object?>{'ok': true});

      final StreamChannelController<Object?> pipe =
          StreamChannelController<Object?>(sync: true);
      channel = pipe;
      created.driftOut = pipe.local.stream.listen((Object? message) {
        created.send(<String, Object?>{'db': linkEncodeValue(message)});
      });

      final DriftServer? server = _driftServer;
      if (server != null) {
        unawaited(server.serve(pipe.foreign).catchError((Object _) {}));
      }

      while (await messages.moveNext()) {
        final Object? raw = messages.current;
        if (raw is! String) {
          break;
        }
        if (raw.length > _kLinkMaxMessage) {
          closeCode = 1009;
          break;
        }
        final Object? decodedMessage;
        try {
          decodedMessage = jsonDecode(raw);
        } catch (_) {
          continue;
        }
        if (decodedMessage is! Map) continue;
        final Map<String, Object?> m = decodedMessage.cast<String, Object?>();

        if (m.containsKey('ping')) {
          created.send(const <String, Object?>{'pong': 1});
          continue;
        }
        if (m.containsKey('db')) {
          try {
            pipe.local.sink.add(linkDecodeValue(m['db']));
          } catch (_) {}
          continue;
        }
        if (m.containsKey('cancel')) {
          final int? id = (m['cancel'] as num?)?.toInt();
          if (id != null) created.pending.remove(id)?.cancel();
          continue;
        }
        if (m.containsKey('call') && m['id'] is num) {
          final int id = (m['id'] as num).toInt();
          final String call = m['call'] as String? ?? '';
          final Map<String, Object?> args =
              (m['args'] as Map?)?.cast<String, Object?>() ??
              const <String, Object?>{};
          unawaited(_handleCall(created, id, call, args));
          continue;
        }
      }
    } catch (_) {
      // A broken socket is simply closed below.
    } finally {
      noLongerWaiting();
      final _Connection? created = connection;
      if (created != null) {
        _connections.remove(created);
        for (final AiCancelToken token in created.pending.values) {
          token.cancel();
        }
        created.pending.clear();
        await created.driftOut?.cancel();
        created.driftOut = null;
      }
      final StreamChannelController<Object?>? pipe = channel;
      if (pipe != null) {
        try {
          await pipe.local.sink.close();
        } catch (_) {}
      }
      final _Computer? owner = computer;
      if (owner != null && _computers.containsKey(owner.id)) {
        owner.open = _connections.any((c) => c.computerId == owner.id);
        if (!owner.open) _touchIdle();
        _emitComputers();
      }
      try {
        if (created == null || !created.socketClosed) {
          await socket.close(closeCode);
        }
      } catch (_) {}
      await messages.cancel();
    }
  }

  Future<void> _handleCall(
    _Connection connection,
    int id,
    String call,
    Map<String, Object?> args,
  ) async {
    try {
      switch (call) {
        case 'understand':
          final AiRequest request = decodeAiRequest(args['request']);
          final Duration? limit = args['limitMs'] is num
              ? Duration(milliseconds: (args['limitMs']! as num).toInt())
              : null;
          final AiCancelToken token = AiCancelToken();
          connection.pending[id] = token;
          final RemoteOutcome<AiUnderstanding> outcome;
          try {
            outcome = await ai.understand(request, cancel: token, limit: limit);
          } finally {
            connection.pending.remove(id);
          }
          connection.send(<String, Object?>{
            'id': id,
            'result': encodeUnderstandingOutcome(outcome),
          });
          return;
        case 'readPhoto':
          final Object? image = linkDecodeValue(args['image']);
          if (image is! Uint8List) {
            connection.send(<String, Object?>{'id': id, 'error': 'args'});
            return;
          }
          final PhotoKind kind = PhotoKind.values.byName(
            args['kind'] as String,
          );
          final DateTime today = DateTime.parse(args['today'] as String);
          final String currency = args['currency'] as String? ?? 'Rs';
          final AiCancelToken token = AiCancelToken();
          connection.pending[id] = token;
          final RemoteOutcome<PhotoReading> outcome;
          try {
            outcome = await ai.readPhoto(
              image,
              kind,
              today: today,
              currency: currency,
              cancel: token,
            );
          } finally {
            connection.pending.remove(id);
          }
          connection.send(<String, Object?>{
            'id': id,
            'result': encodePhotoOutcome(outcome),
          });
          return;
        case 'order':
          final bool photo = args['photo'] == true;
          final List<AiService> services = await ai.order(null, photo);
          connection.send(<String, Object?>{
            'id': id,
            'result': <String>[for (final s in services) s.name],
          });
          return;
        case 'calendars':
          final List<LinkCalendar> list = await calendars();
          connection.send(<String, Object?>{
            'id': id,
            'result': <Map<String, Object?>>[
              for (final calendar in list) calendar.toJson(),
            ],
          });
          return;
        case 'disconnect':
          connection.send(<String, Object?>{'id': id, 'result': null});
          final _Computer? computer = _computers[connection.computerId];
          if (computer != null) {
            _computers.remove(computer.id);
            _byToken.remove(computer.token);
            _touchIdle();
            _emitComputers();
          }
          connection.close(4401);
          return;
        default:
          connection.send(<String, Object?>{'id': id, 'error': 'unknown'});
          return;
      }
    } catch (_) {
      // Never send exception text: it may carry a key or a service address.
      connection.send(<String, Object?>{'id': id, 'error': 'failed'});
    }
  }
}

/// The names a computer is shown under. Never the browser's own text.
String friendlyAgent(String? userAgent) {
  final String ua = userAgent ?? '';
  if (ua.isEmpty) return 'A computer';
  String? os;
  if (ua.contains('Windows')) {
    os = 'Windows';
  } else if (ua.contains('Android')) {
    os = 'Android';
  } else if (ua.contains('iPhone')) {
    os = 'iPhone';
  } else if (ua.contains('iPad')) {
    os = 'iPad';
  } else if (ua.contains('Mac OS X') || ua.contains('Macintosh')) {
    os = 'Mac';
  } else if (ua.contains('CrOS')) {
    os = 'ChromeOS';
  } else if (ua.contains('Linux')) {
    os = 'Linux';
  }
  if (os == null) return 'A computer';

  if (ua.contains('Edg/') ||
      ua.contains('EdgA/') ||
      ua.contains('EdgiOS/') ||
      ua.contains('Edge/')) {
    return 'Edge on $os';
  }
  if (ua.contains('Firefox/') || ua.contains('FxiOS/')) {
    return 'Firefox on $os';
  }
  if (ua.contains('Safari/') &&
      !ua.contains('Chrome/') &&
      !ua.contains('Chromium/')) {
    return 'Safari on $os';
  }
  if (ua.contains('Chrome/') || ua.contains('Chromium/')) {
    return 'Chrome on $os';
  }
  return 'A computer';
}

/// The default address finder: the phone's private IPv4 on Wi-Fi, then a
/// hotspot, then any other private address. Never mobile, tunnel, loopback or
/// link-local interfaces.
Future<List<String>> findLinkAddresses() async {
  final List<String> wifi = <String>[];
  final List<String> hotspot = <String>[];
  final List<String> other = <String>[];

  List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
  } catch (_) {
    return const <String>[];
  }

  for (final NetworkInterface iface in interfaces) {
    final String name = iface.name.toLowerCase();
    if (name.startsWith('rmnet') ||
        name.startsWith('tun') ||
        name.startsWith('ppp') ||
        name.startsWith('lo')) {
      continue;
    }
    for (final InternetAddress address in iface.addresses) {
      if (address.type != InternetAddressType.IPv4) continue;
      if (address.isLoopback || address.isLinkLocal) continue;
      final String raw = address.address;
      if (!_isPrivate(raw)) continue;
      final List<String> list = name.startsWith('wlan')
          ? wifi
          : (name.startsWith('ap') || name.startsWith('swlan'))
          ? hotspot
          : other;
      list.add(raw);
    }
  }
  return <String>[...wifi, ...hotspot, ...other];
}

bool _isPrivate(String ipv4) {
  final List<int> parts = ipv4.split('.').map(int.parse).toList();
  if (parts.length != 4) return false;
  if (parts[0] == 10) return true;
  if (parts[0] == 172 && parts[1] >= 16 && parts[1] <= 31) return true;
  if (parts[0] == 192 && parts[1] == 168) return true;
  return false;
}

final class _Page {
  const _Page({
    required this.bytes,
    required this.zipped,
    required this.type,
    required this.etag,
  });

  final Uint8List bytes;
  final Uint8List? zipped;
  final String type;
  final String etag;
}

final class _Computer {
  _Computer({required this.id, required this.name, required this.token});

  final String id;
  final String name;
  final String token;
  bool open = false;
}

final class _Connection {
  _Connection({
    required this.computerId,
    required this.socket,
    required this.send,
  });

  final String computerId;
  final WebSocket socket;
  final void Function(Map<String, Object?> message) send;

  final Map<int, AiCancelToken> pending = <int, AiCancelToken>{};
  final List<void Function()> onClose = <void Function()>[];
  StreamSubscription<Object?>? driftOut;
  bool _closed = false;
  bool socketClosed = false;

  void close(int code) {
    if (_closed) return;
    _closed = true;
    socketClosed = true;
    for (final AiCancelToken token in pending.values) {
      token.cancel();
    }
    pending.clear();
    for (final void Function() callbacks in onClose) {
      try {
        callbacks();
      } catch (_) {}
    }
    unawaited(driftOut?.cancel());
    try {
      socket.close(code);
    } catch (_) {}
  }
}

/// Wraps the phone's own executor for the remote server: the browser never
/// migrates, and statements that would escape the app's database are refused.
final class _LinkExecutor extends QueryExecutor {
  _LinkExecutor(this.host);

  final LinkHost host;
  final Set<int> _intercepted = <int>{};

  QueryExecutor get _inner {
    final QueryExecutor inner = host.db.executor;
    _intercepted.add(identityHashCode(inner));
    return inner;
  }

  @override
  SqlDialect get dialect => host.db.executor.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) async {
    if (user.schemaVersion != host.db.schemaVersion) {
      throw StateError('The browser and phone have different data versions');
    }
    // Always open the phone's database with the phone's own settings, never
    // the browser's migration or PRAGMAs.
    await host.db.executor.ensureOpen(host.db);
    return false;
  }

  @override
  Future<void> runBatched(BatchedStatements statements) {
    for (final String sql in statements.statements) {
      _check(sql);
    }
    return _inner.runBatched(statements);
  }

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) {
    _check(statement);
    return _inner.runCustom(statement, args);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) {
    _check(statement);
    return _inner.runInsert(statement, args);
  }

  @override
  Future<int> runDelete(String statement, List<Object?> args) {
    _check(statement);
    return _inner.runDelete(statement, args);
  }

  @override
  Future<int> runUpdate(String statement, List<Object?> args) {
    _check(statement);
    return _inner.runUpdate(statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) {
    _check(statement);
    return _inner.runSelect(statement, args);
  }

  @override
  TransactionExecutor beginTransaction() {
    final TransactionExecutor tx = _inner.beginTransaction();
    return _LinkTransaction(tx, this);
  }

  @override
  QueryExecutor beginExclusive() {
    final QueryExecutor ex = _inner.beginExclusive();
    return _LinkExclusive(ex, this);
  }

  @override
  Future<void> close() async {
    // Stopping the link must never close the phone's database.
  }

  void _check(String statement) {
    if (linkStatementAllowed(statement)) return;
    throw StateError('That statement is not allowed over the link');
  }
}

final class _LinkTransaction implements TransactionExecutor {
  _LinkTransaction(this.inner, this.owner);

  final TransactionExecutor inner;
  final _LinkExecutor owner;

  @override
  SqlDialect get dialect => inner.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) => inner.ensureOpen(user);

  @override
  Future<void> runBatched(BatchedStatements statements) {
    for (final String sql in statements.statements) {
      owner._check(sql);
    }
    return inner.runBatched(statements);
  }

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) {
    owner._check(statement);
    return inner.runCustom(statement, args);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runInsert(statement, args);
  }

  @override
  Future<int> runDelete(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runDelete(statement, args);
  }

  @override
  Future<int> runUpdate(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runUpdate(statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) {
    owner._check(statement);
    return inner.runSelect(statement, args);
  }

  @override
  TransactionExecutor beginTransaction() =>
      _LinkTransaction(inner.beginTransaction(), owner);

  @override
  QueryExecutor beginExclusive() =>
      _LinkExclusive(inner.beginExclusive(), owner);

  @override
  Future<void> rollback() => inner.rollback();

  @override
  Future<void> send() => inner.send();

  @override
  bool get supportsNestedTransactions => inner.supportsNestedTransactions;

  @override
  Future<void> close() => inner.close();
}

final class _LinkExclusive implements QueryExecutor {
  _LinkExclusive(this.inner, this.owner);

  final QueryExecutor inner;
  final _LinkExecutor owner;

  @override
  SqlDialect get dialect => inner.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) => inner.ensureOpen(user);

  @override
  Future<void> runBatched(BatchedStatements statements) {
    for (final String sql in statements.statements) {
      owner._check(sql);
    }
    return inner.runBatched(statements);
  }

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) {
    owner._check(statement);
    return inner.runCustom(statement, args);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runInsert(statement, args);
  }

  @override
  Future<int> runDelete(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runDelete(statement, args);
  }

  @override
  Future<int> runUpdate(String statement, List<Object?> args) {
    owner._check(statement);
    return inner.runUpdate(statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) {
    owner._check(statement);
    return inner.runSelect(statement, args);
  }

  @override
  QueryExecutor beginExclusive() =>
      _LinkExclusive(inner.beginExclusive(), owner);

  @override
  TransactionExecutor beginTransaction() =>
      _LinkTransaction(inner.beginTransaction(), owner);

  @override
  Future<void> close() => inner.close();
}

final RegExp _allowedStart = RegExp(
  r'^\s*(select|with|insert|replace|update|delete)\b',
  caseSensitive: false,
);

/// Only a single statement that reads or changes rows may come over the link.
/// Everything else could outlive the connection, such as a trigger, or reach
/// another file. Comments are refused: nothing Aurora sends has one, and they
/// can hide where a text ends.
bool linkStatementAllowed(String sql) {
  if (!_allowedStart.hasMatch(sql)) return false;
  int i = 0;
  while (i < sql.length) {
    final String c = sql[i];
    final String next = i + 1 < sql.length ? sql[i + 1] : '';
    if (c == '\u0000') return false;
    if ((c == '-' && next == '-') || (c == '/' && next == '*')) return false;
    if (c == ';') return sql.substring(i + 1).trim().isEmpty;
    final String? end = switch (c) {
      "'" || '"' || '`' => c,
      '[' => ']',
      _ => null,
    };
    if (end == null) {
      i++;
      continue;
    }
    i++;
    while (true) {
      final int close = sql.indexOf(end, i);
      if (close < 0) return false;
      i = close + 1;
      // A doubled quote is a quote inside the text.
      if (end != ']' && i < sql.length && sql[i] == end) {
        i++;
        continue;
      }
      break;
    }
  }
  return true;
}
