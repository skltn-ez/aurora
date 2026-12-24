/// Aurora online: the HTTP side, over `package:http`.
///
/// Auth calls go to `/auth/v1/...`, data calls to
/// `/rest/v1/rpc/aurora_*`. Tokens come from and go to a [TokenStore]. Every
/// failure becomes an [OnlineException], or one of the three internal types
/// the sync handles itself: [OnlineEpochException], [OnlineBehindException]
/// and [OnlineSayHelloException]. Nothing here logs or puts a token in an
/// error.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../online_ports.dart';
import 'crypto.dart' show KdfInfo;

/// The sign-in tokens and who they belong to. [toString] never shows them.
final class OnlineTokens {
  const OnlineTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    this.email,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String userId;
  final String? email;

  @override
  String toString() => 'OnlineTokens(user: $userId)';
}

/// Where the sign-in tokens live: secure storage on the phone, the browser's
/// own store on the web. Never the database.
abstract interface class TokenStore {
  Future<OnlineTokens?> read();
  Future<void> save(OnlineTokens tokens);
  Future<void> clear();
}

/// The server no longer has our epoch (another device changed the
/// passphrase, or the copy was deleted).
final class OnlineEpochException implements Exception {
  const OnlineEpochException();
  @override
  String toString() => 'OnlineEpochException';
}

/// Somebody wrote to the copy between our read and the commit.
final class OnlineBehindException implements Exception {
  const OnlineBehindException();
  @override
  String toString() => 'OnlineBehindException';
}

/// This sign-in has not said hello yet.
final class OnlineSayHelloException implements Exception {
  const OnlineSayHelloException();
  @override
  String toString() => 'OnlineSayHelloException';
}

/// What a copy says about itself.
final class OnlineRemoteCopy {
  const OnlineRemoteCopy({
    required this.epoch,
    required this.kdf,
    required this.wrapped,
    required this.head,
    required this.synced,
  });

  final int epoch;
  final Object? kdf;
  final String wrapped;
  final int head;

  /// When the copy was last written, in milliseconds.
  final int? synced;
}

final class OnlineRemoteState {
  const OnlineRemoteState({required this.now, required this.copy});

  final int now;
  final OnlineRemoteCopy? copy;
}

final class OnlinePushedRow {
  const OnlinePushedRow({
    required this.k,
    required this.stamp,
    required this.body,
  });

  final String k;
  final int stamp;
  final String body;
}

final class OnlinePushResult {
  const OnlinePushResult({
    required this.head,
    required this.wrote,
    required this.now,
  });

  final int head;
  final int wrote;
  final int now;
}

final class OnlinePullRow {
  const OnlinePullRow({
    required this.k,
    required this.stamp,
    required this.seq,
    required this.body,
  });

  final String k;
  final int stamp;
  final int seq;
  final String body;
}

final class OnlinePullResult {
  const OnlinePullResult({
    required this.head,
    required this.rows,
    required this.now,
  });

  final int head;
  final List<OnlinePullRow> rows;
  final int now;
}

/// One signed-in device, as the account page lists them.
final class OnlineDeviceInfo {
  const OnlineDeviceInfo({
    required this.id,
    required this.name,
    required this.seen,
    required this.browser,
    required this.me,
  });

  final String id;
  final String name;
  final DateTime seen;
  final bool browser;
  final bool me;
}

final class OnlineApi {
  OnlineApi({
    required String baseUrl,
    required this.publicKey,
    required http.Client client,
    required this.tokens,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 20),
    this.refreshBefore = const Duration(seconds: 60),
  }) : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
       _client = client,
       _now = now ?? DateTime.now;

  final String baseUrl;
  final String publicKey;
  final http.Client _client;
  final TokenStore tokens;
  final DateTime Function() _now;
  final Duration timeout;

  /// Refresh a token that ends sooner than this.
  final Duration refreshBefore;

  Future<OnlineTokens>? _refreshing;

  // ---------------------------------------------------------------------
  // Auth

  /// POST /auth/v1/signup?redirect_to=...
  Future<void> signUp(
    String email,
    String password, {
    required String redirectTo,
  }) async {
    final response = await _sendAuth(
      'signup',
      query: <String, String>{'redirect_to': redirectTo},
      body: <String, Object?>{'email': email, 'password': password},
    );
    _checkAuth(response, wrongLoginIs: false);
    await _saveSessionIfAny(response);
  }

  /// POST /auth/v1/resend?redirect_to=...
  Future<void> resend(String email, {required String redirectTo}) async {
    final response = await _sendAuth(
      'resend',
      query: <String, String>{'redirect_to': redirectTo},
      body: <String, Object?>{'type': 'signup', 'email': email},
    );
    _checkAuth(response, wrongLoginIs: false);
  }

  /// POST /auth/v1/token?grant_type=password
  Future<OnlineTokens> signIn(String email, String password) async {
    final response = await _sendAuth(
      'token',
      query: <String, String>{'grant_type': 'password'},
      body: <String, Object?>{'email': email, 'password': password},
    );
    _checkAuth(response, wrongLoginIs: true);
    final session = _parseSession(response);
    if (session == null) throw const OnlineException(OnlineProblem.service);
    await tokens.save(session);
    return session;
  }

  /// Force a refresh now. Refused means signed out; a server fault does not.
  Future<OnlineTokens> refreshNow() => _refreshOnce();

  /// POST /auth/v1/recover?redirect_to=...
  Future<void> recover(String email, {required String redirectTo}) async {
    final response = await _sendAuth(
      'recover',
      query: <String, String>{'redirect_to': redirectTo},
      body: <String, Object?>{'email': email},
    );
    _checkAuth(response, wrongLoginIs: false);
  }

  /// PUT /auth/v1/user with a new password.
  Future<void> setPassword(String password) async {
    final response = await _authorized(
      (token) => http.Request('PUT', _url('/auth/v1/user'))
        ..headers.addAll(<String, String>{
          'apikey': publicKey,
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        })
        ..body = jsonEncode(<String, Object?>{'password': password}),
    );
    if (response.statusCode == 200 || response.statusCode == 204) return;
    _throwAuthFailure(response);
  }

  /// POST /auth/v1/logout?scope=local and forget the tokens here.
  Future<void> signOutLocal() async {
    final response = await _authorized(
      (token) =>
          http.Request(
              'POST',
              _url('/auth/v1/logout', <String, String>{'scope': 'local'}),
            )
            ..headers.addAll(<String, String>{
              'apikey': publicKey,
              'Authorization': 'Bearer $token',
            }),
    );
    // The sign-in may be gone already, such as after this device was removed.
    final gone = _authErrorCode(response) == 'session_not_found';
    if (response.statusCode != 204 && response.statusCode != 200 && !gone) {
      _throwAuthFailure(response);
    }
    await tokens.clear();
  }

  /// The stored tokens, if any.
  Future<OnlineTokens?> currentTokens() => tokens.read();

  // ---------------------------------------------------------------------
  // Data

  /// POST /rest/v1/rpc/aurora_hello. Also names this device.
  Future<OnlineRemoteState> hello(String name, String kind) async {
    final json = await _rpc('hello', <String, Object?>{
      'p_name': name,
      'p_kind': kind,
    });
    return _parseState(json);
  }

  /// POST /rest/v1/rpc/aurora_state
  Future<OnlineRemoteState> state() async {
    final json = await _rpc('state', const <String, Object?>{});
    return _parseState(json);
  }

  /// POST /rest/v1/rpc/aurora_begin_epoch
  Future<int> beginEpoch(KdfInfo kdf, String wrapped) async {
    final json = await _rpc('begin_epoch', <String, Object?>{
      'p_kdf': kdf.toJson(),
      'p_wrapped': wrapped,
    });
    if (json is! int) throw const OnlineException(OnlineProblem.service);
    return json;
  }

  /// POST /rest/v1/rpc/aurora_commit_epoch
  Future<OnlineRemoteState> commitEpoch(int epoch, int seen) async {
    final json = await _rpc('commit_epoch', <String, Object?>{
      'p_epoch': epoch,
      'p_seen': seen,
    });
    return _parseState(json);
  }

  /// POST /rest/v1/rpc/aurora_push
  Future<OnlinePushResult> push(int epoch, List<OnlinePushedRow> rows) async {
    final json = await _rpc('push', <String, Object?>{
      'p_epoch': epoch,
      'p_rows': <Map<String, Object?>>[
        for (final row in rows)
          <String, Object?>{'k': row.k, 's': row.stamp, 'b': row.body},
      ],
    });
    final map = _asMap(json);
    return OnlinePushResult(
      head: _asInt(map['head']),
      wrote: _asInt(map['wrote']),
      now: _asInt(map['now']),
    );
  }

  /// POST /rest/v1/rpc/aurora_pull
  Future<OnlinePullResult> pull(int epoch, int after) async {
    final json = await _rpc('pull', <String, Object?>{
      'p_epoch': epoch,
      'p_after': after,
    });
    final map = _asMap(json);
    final rawRows = map['rows'];
    if (rawRows is! List) throw const OnlineException(OnlineProblem.service);
    return OnlinePullResult(
      head: _asInt(map['head']),
      now: _asInt(map['now']),
      rows: <OnlinePullRow>[
        for (final raw in rawRows) _parsePullRow(_asMap(raw)),
      ],
    );
  }

  /// POST /rest/v1/rpc/aurora_devices
  Future<List<OnlineDeviceInfo>> devices() async {
    final json = await _rpc('devices', const <String, Object?>{});
    if (json is! List) throw const OnlineException(OnlineProblem.service);
    return <OnlineDeviceInfo>[
      for (final raw in json) _parseDevice(_asMap(raw)),
    ];
  }

  /// POST /rest/v1/rpc/aurora_remove
  Future<void> removeDevice(String? id) async {
    await _rpc('remove', <String, Object?>{'p_id': id});
  }

  /// POST /rest/v1/rpc/aurora_delete_copy
  Future<void> deleteCopy() async {
    await _rpc('delete_copy', const <String, Object?>{});
  }

  // ---------------------------------------------------------------------
  // Plumbing

  Uri _url(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Map<String, String> get _baseHeaders => <String, String>{
    'apikey': publicKey,
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Future<http.Response> _sendAuth(
    String path, {
    Map<String, String>? query,
    required Map<String, Object?> body,
  }) {
    final request = http.Request('POST', _url('/auth/v1/$path', query))
      ..headers.addAll(_baseHeaders)
      ..body = jsonEncode(body);
    return _perform(request);
  }

  /// Run a request with the auth header. A 401 is answered by one refresh and
  /// one more try. The token is never put anywhere but the header.
  Future<http.Response> _authorized(
    http.BaseRequest Function(String token) build,
  ) async {
    var session = await _validTokens();
    var response = await _perform(build(session.accessToken));
    if (response.statusCode == 401) {
      session = await _refreshOnce();
      response = await _perform(build(session.accessToken));
      if (response.statusCode == 401) {
        throw const OnlineException(OnlineProblem.signedOut);
      }
    }
    return response;
  }

  Future<OnlineTokens> _validTokens() async {
    final current = await tokens.read();
    if (current == null) throw const OnlineException(OnlineProblem.signedOut);
    if (!current.expiresAt.isAfter(_now().add(refreshBefore))) {
      return _refreshOnce();
    }
    return current;
  }

  /// Only one refresh is in flight at a time, however many callers wait.
  Future<OnlineTokens> _refreshOnce() {
    final pending = _refreshing;
    if (pending != null) return pending;
    late final Future<OnlineTokens> future;
    future = _refreshToken().whenComplete(() {
      if (identical(_refreshing, future)) _refreshing = null;
    });
    _refreshing = future;
    return future;
  }

  Future<OnlineTokens> _refreshToken() async {
    final current = await tokens.read();
    if (current == null) throw const OnlineException(OnlineProblem.signedOut);
    final response = await _sendAuth(
      'token',
      query: <String, String>{'grant_type': 'refresh_token'},
      body: <String, Object?>{'refresh_token': current.refreshToken},
    );
    if (response.statusCode == 200) {
      final refreshed = _parseSession(response, previous: current);
      if (refreshed == null) {
        throw const OnlineException(OnlineProblem.service);
      }
      await tokens.save(refreshed);
      return refreshed;
    }
    // A server fault or no connection never signs anybody out.
    if (response.statusCode >= 500) {
      throw const OnlineException(OnlineProblem.service);
    }
    final error = _authErrorCode(response);
    if (response.statusCode == 429 ||
        error == 'over_request_rate_limit' ||
        error == 'too_many_requests') {
      throw const OnlineException(OnlineProblem.tooManyTries);
    }
    if (response.statusCode == 400) {
      // A refresh token the server no longer accepts signs this device out.
      // Any other 400 is a server answer we do not understand, so the
      // tokens stay and the next try is not treated as signed out.
      const revoked = <String>{
        'refresh_token_not_found',
        'refresh_token_already_used',
        'session_expired',
        'session_not_found',
        'user_not_found',
        'user_banned',
        'invalid_grant',
      };
      if (error != null && revoked.contains(error)) {
        await tokens.clear();
        throw const OnlineException(OnlineProblem.signedOut);
      }
      throw const OnlineException(OnlineProblem.service);
    }
    if (response.statusCode == 401) {
      await tokens.clear();
      throw const OnlineException(OnlineProblem.signedOut);
    }
    throw const OnlineException(OnlineProblem.service);
  }

  /// POST /rest/v1/rpc/aurora_* (the named function).
  Future<Object?> _rpc(String name, Map<String, Object?> body) async {
    final response = await _authorized(
      (token) => http.Request('POST', _url('/rest/v1/rpc/aurora_$name'))
        ..headers.addAll(<String, String>{
          ..._baseHeaders,
          'Authorization': 'Bearer $token',
        })
        ..body = jsonEncode(body),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      try {
        return jsonDecode(response.body);
      } catch (_) {
        throw const OnlineException(OnlineProblem.service);
      }
    }
    _throwRpcFailure(response);
  }

  Future<http.Response> _perform(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on OnlineException {
      rethrow;
    } on TimeoutException {
      throw const OnlineException(OnlineProblem.offline);
    } on http.ClientException {
      throw const OnlineException(OnlineProblem.offline);
    } catch (_) {
      throw const OnlineException(OnlineProblem.offline);
    }
  }

  Map<String, Object?> _errorJson(http.Response response) {
    if (response.body.isEmpty) return const <String, Object?>{};
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map
          ? decoded.map((key, value) => MapEntry('$key', value))
          : const <String, Object?>{};
    } catch (_) {
      return const <String, Object?>{};
    }
  }

  String? _authErrorCode(http.Response response) {
    final json = _errorJson(response);
    final raw = json['error_code'] ?? json['code'];
    return raw is String ? raw : null;
  }

  void _checkAuth(http.Response response, {required bool wrongLoginIs}) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final code = _authErrorCode(response);
    switch (code) {
      case 'invalid_credentials':
      case 'invalid_grant':
        if (wrongLoginIs) {
          throw const OnlineException(OnlineProblem.wrongLogin);
        }
        throw const OnlineException(OnlineProblem.service);
      case 'email_not_confirmed':
        throw const OnlineException(OnlineProblem.notConfirmed);
      case 'same_password':
        throw const OnlineException(OnlineProblem.samePassword);
      case 'signup_disabled':
      case 'user_banned':
        throw const OnlineException(OnlineProblem.closed);
      case 'over_request_rate_limit':
      case 'too_many_requests':
        throw const OnlineException(OnlineProblem.tooManyTries);
    }
    if (response.statusCode == 429) {
      throw const OnlineException(OnlineProblem.tooManyTries);
    }
    throw const OnlineException(OnlineProblem.service);
  }

  void _throwAuthFailure(http.Response response) =>
      _checkAuth(response, wrongLoginIs: false);

  Future<void> _saveSessionIfAny(http.Response response) async {
    final session = _parseSession(response, allowMissing: true);
    if (session != null) await tokens.save(session);
  }

  OnlineTokens? _parseSession(
    http.Response response, {
    OnlineTokens? previous,
    bool allowMissing = false,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      if (allowMissing) return null;
      throw const OnlineException(OnlineProblem.service);
    }
    if (decoded is! Map) {
      if (allowMissing) return null;
      throw const OnlineException(OnlineProblem.service);
    }
    // Supabase puts the session at the top, or under "session" when it is
    // answering a signup.
    final session = decoded['access_token'] != null
        ? decoded
        : decoded['session'];
    if (session is! Map) {
      if (allowMissing) return null;
      throw const OnlineException(OnlineProblem.service);
    }
    final access = session['access_token'];
    final refresh = session['refresh_token'];
    if (access is! String || refresh is! String) {
      if (allowMissing) return null;
      throw const OnlineException(OnlineProblem.service);
    }
    final expiresIn = session['expires_in'];
    final DateTime expiresAt;
    if (expiresIn is int) {
      expiresAt = _now().add(Duration(seconds: expiresIn));
    } else if (session['expires_at'] is int) {
      expiresAt = DateTime.fromMillisecondsSinceEpoch(
        (session['expires_at'] as int) * 1000,
        isUtc: true,
      );
    } else {
      expiresAt = _now().add(const Duration(hours: 1));
    }
    final user = decoded['user'] ?? session['user'];
    String? userId;
    String? email;
    if (user is Map) {
      if (user['id'] is String) userId = user['id'] as String;
      if (user['email'] is String) email = user['email'] as String;
    }
    final id = userId ?? previous?.userId;
    if (id == null) {
      if (allowMissing) return null;
      throw const OnlineException(OnlineProblem.service);
    }
    return OnlineTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiresAt,
      userId: id,
      email: email ?? previous?.email,
    );
  }

  Never _throwRpcFailure(http.Response response) {
    final json = _errorJson(response);
    final message = json['message'];
    if (message is String) {
      switch (message) {
        case 'removed':
        case 'signed_out':
          throw const OnlineException(OnlineProblem.signedOut);
        case 'say_hello':
          throw const OnlineSayHelloException();
        case 'epoch':
          throw const OnlineEpochException();
        case 'behind':
          throw const OnlineBehindException();
        case 'clock':
          throw const OnlineException(OnlineProblem.clock);
      }
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const OnlineException(OnlineProblem.signedOut);
    }
    if (response.statusCode == 429) {
      throw const OnlineException(OnlineProblem.tooManyTries);
    }
    final code = json['error_code'];
    if (code == 'over_request_rate_limit' || code == 'too_many_requests') {
      throw const OnlineException(OnlineProblem.tooManyTries);
    }
    throw const OnlineException(OnlineProblem.service);
  }

  OnlineRemoteState _parseState(Object? json) {
    final map = _asMap(json);
    final copy = map['copy'];
    OnlineRemoteCopy? parsed;
    if (copy is Map) {
      final epoch = copy['epoch'];
      final wrapped = copy['wrapped'];
      final head = copy['head'];
      final synced = copy['synced'];
      if (epoch is! int || wrapped is! String || head is! int) {
        throw const OnlineException(OnlineProblem.service);
      }
      parsed = OnlineRemoteCopy(
        epoch: epoch,
        kdf: copy['kdf'],
        wrapped: wrapped,
        head: head,
        synced: synced is int ? synced : null,
      );
    } else if (copy != null) {
      throw const OnlineException(OnlineProblem.service);
    }
    return OnlineRemoteState(now: _asInt(map['now']), copy: parsed);
  }

  OnlinePullRow _parsePullRow(Map<String, Object?> row) {
    final k = row['k'];
    final s = row['s'];
    final n = row['n'];
    final b = row['b'];
    if (k is! String || s is! int || n is! int || b is! String) {
      throw const OnlineException(OnlineProblem.service);
    }
    return OnlinePullRow(k: k, stamp: s, seq: n, body: b);
  }

  OnlineDeviceInfo _parseDevice(Map<String, Object?> row) {
    final id = row['id'];
    final name = row['name'];
    final seen = row['seen'];
    final kind = row['kind'];
    final me = row['me'];
    if (id is! String ||
        name is! String ||
        seen is! int ||
        kind is! String ||
        me is! bool) {
      throw const OnlineException(OnlineProblem.service);
    }
    return OnlineDeviceInfo(
      id: id,
      name: name,
      seen: DateTime.fromMillisecondsSinceEpoch(seen, isUtc: true),
      browser: kind == 'browser',
      me: me,
    );
  }

  Map<String, Object?> _asMap(Object? value) {
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', item));
    }
    throw const OnlineException(OnlineProblem.service);
  }

  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw const OnlineException(OnlineProblem.service);
  }
}

/// Not used for secrets; only to make an id look like a UUID in fakes.
String randomId(int length) {
  final random = Random.secure();
  const chars = '0123456789abcdef';
  return String.fromCharCodes(
    List<int>.generate(length, (_) => chars.codeUnitAt(random.nextInt(16))),
  );
}
