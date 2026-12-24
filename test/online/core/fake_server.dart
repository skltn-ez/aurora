// A fake Supabase that behaves like online/supabase/schema.sql, as an
// `http.Client`. It is only for tests and never touches the network.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

final class FakeUser {
  FakeUser({
    required this.id,
    required this.email,
    required this.password,
    this.confirmed = false,
  });

  final String id;
  final String email;
  String password;
  bool confirmed;
}

final class FakeSession {
  FakeSession({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
  });

  final String id;
  final String userId;
  String name;
  String kind;
  bool registered = false;
  bool removed = false;
  DateTime seen = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  String accessToken = '';
  String refreshToken = '';
  DateTime expiresAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

final class FakeEpoch {
  FakeEpoch({
    required this.epoch,
    required this.live,
    required this.kdf,
    required this.wrapped,
  });

  final int epoch;
  bool live;
  final Object? kdf;
  final String wrapped;
  int head = 0;
  DateTime synced = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

final class FakeItem {
  FakeItem({
    required this.k,
    required this.stamp,
    required this.seq,
    required this.body,
  });

  final String k;
  int stamp;
  int seq;
  String body;
}

class FakeServer extends http.BaseClient {
  FakeServer({DateTime Function()? now, this.autoConfirm = false})
    : _now = now ?? DateTime.now;

  DateTime Function() _now;
  final bool autoConfirm;

  // Switches for tests.
  bool offline = false;
  bool failWith500 = false;
  int loseAnswers = 0;
  int losePushAnswers = 0;

  /// The next this many pushes answer 500, as a server fault would.
  int failPushes = 0;
  Duration? delay;

  /// Called after a push was handled, before its answer goes back. A test
  /// can change a row here, as a user would while the push is in flight.
  Future<void> Function()? duringPush;

  int expiresInSeconds = 3600;
  int refreshCalls = 0;
  int pushCalls = 0;
  int pullCalls = 0;

  /// When set, a refresh answers 400 with this error code.
  String? refreshErrorCode;

  /// When set, setting a password answers 422 with this error code.
  String? passwordErrorCode;

  /// The redirect_to the last resend asked for.
  String? lastResendRedirect;

  /// When true, every commit answers "behind".
  bool commitBehind = false;

  /// The next commit succeeds, but its answer is lost.
  bool loseCommitAnswer = false;

  /// The next commit succeeds, then answers "epoch".
  bool failCommitEpochOnce = false;

  final Map<String, FakeUser> usersByEmail = <String, FakeUser>{};
  final Map<String, FakeUser> usersById = <String, FakeUser>{};
  final Map<String, FakeSession> sessions = <String, FakeSession>{};
  final Map<String, String> accessTokens = <String, String>{};
  final Map<String, String> refreshTokens = <String, String>{};
  final Map<String, Map<int, FakeEpoch>> epochs =
      <String, Map<int, FakeEpoch>>{};
  final Map<String, Map<String, FakeItem>> items =
      <String, Map<String, FakeItem>>{};

  DateTime get now => _now();
  set now(DateTime value) => _now = () => value;
  void advance(Duration duration) {
    final next = _now().add(duration);
    _now = () => next;
  }

  int get nowMs => _now().millisecondsSinceEpoch;

  final Random _random = Random(1234);

  String _token(String prefix) {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return '$prefix-${base64Url.encode(bytes).replaceAll('=', '')}';
  }

  String _uuid() => _token('s');

  /// Simulate the user opening the email link.
  void confirm(String email) {
    final user = usersByEmail[email.toLowerCase()];
    if (user != null) user.confirmed = true;
  }

  String _key(String userId, int epoch) => '$userId/$epoch';

  FakeEpoch? liveEpoch(String userId) {
    final map = epochs[userId];
    if (map == null) return null;
    for (final epoch in map.values) {
      if (epoch.live) return epoch;
    }
    return null;
  }

  /// Another device changed the passphrase: our epoch is no longer live.
  void removeLiveEpoch(String userId) {
    epochs[userId]?.removeWhere((_, epoch) => epoch.live);
  }

  /// The sign-in was removed by another device.
  void removeSession(String id) {
    sessions[id]?.removed = true;
  }

  /// Mark every session of [userId] except [keepSessionId] removed.
  void removeOtherSessions(String userId, {String? keepSessionId}) {
    for (final session in sessions.values) {
      if (session.userId == userId && session.id != keepSessionId) {
        session.removed = true;
      }
    }
  }

  /// Rows the server holds for a user and epoch.
  List<FakeItem> itemsOf(String userId, int epoch) {
    final map = items[_key(userId, epoch)];
    if (map == null) return <FakeItem>[];
    return map.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
  }

  // -------------------------------------------------------------------
  // http.Client

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) {
      throw http.ClientException('No connection');
    }
    if (delay != null) await Future<void>.delayed(delay!);
    final body = await request.finalize().bytesToString();
    final http.StreamedResponse response;
    if (failWith500) {
      response = _json(500, <String, Object?>{'message': 'server error'});
    } else {
      response = await _route(request, body);
    }
    final isPush = request.url.path.endsWith('aurora_push');
    if (isPush && response.statusCode == 200 && duringPush != null) {
      final hook = duringPush;
      duringPush = null;
      await hook!();
    }
    if (loseAnswers > 0 ||
        (isPush && losePushAnswers > 0 && response.statusCode == 200)) {
      if (loseAnswers > 0) {
        loseAnswers--;
      } else {
        losePushAnswers--;
      }
      throw http.ClientException('The answer was lost');
    }
    return response;
  }

  @override
  void close() {}

  // -------------------------------------------------------------------
  // Routing

  Future<http.StreamedResponse> _route(
    http.BaseRequest request,
    String body,
  ) async {
    final uri = request.url;
    final path = uri.path;
    Object? input;
    if (body.isNotEmpty) {
      try {
        input = jsonDecode(body);
      } catch (_) {
        return _json(400, <String, Object?>{'error_code': 'bad_json'});
      }
    }
    final map = input is Map
        ? input.map((key, value) => MapEntry('$key', value))
        : <String, Object?>{};

    if (path.startsWith('/auth/v1/')) {
      return _auth(path, uri.queryParameters, map, request);
    }
    if (path.startsWith('/rest/v1/rpc/aurora_')) {
      final name = path.substring('/rest/v1/rpc/aurora_'.length);
      return _rpc(name, map, request);
    }
    return _json(404, <String, Object?>{'message': 'not found'});
  }

  Future<http.StreamedResponse> _auth(
    String path,
    Map<String, String> query,
    Map<String, Object?> body,
    http.BaseRequest request,
  ) async {
    switch (path) {
      case '/auth/v1/signup':
        final email = body['email'];
        final password = body['password'];
        if (email is! String || password is! String) {
          return _json(400, <String, Object?>{'error_code': 'bad_request'});
        }
        final key = email.toLowerCase();
        if (usersByEmail.containsKey(key)) {
          return _json(422, <String, Object?>{
            'error_code': 'user_already_exists',
          });
        }
        final user = FakeUser(
          id: 'user-${_random.nextInt(1 << 32)}',
          email: key,
          password: password,
          confirmed: autoConfirm,
        );
        usersByEmail[key] = user;
        usersById[user.id] = user;
        return _json(200, <String, Object?>{
          'id': user.id,
          'email': user.email,
          'confirmation_sent_at': _now().toIso8601String(),
        });

      case '/auth/v1/resend':
        lastResendRedirect = query['redirect_to'];
        return _json(200, <String, Object?>{});

      case '/auth/v1/recover':
        return _json(200, <String, Object?>{});

      case '/auth/v1/token':
        final grant = query['grant_type'];
        if (grant == 'password') {
          final email = body['email'];
          final password = body['password'];
          final user = email is String
              ? usersByEmail[email.toLowerCase()]
              : null;
          if (user == null || password != user.password) {
            return _json(400, <String, Object?>{
              'error_code': 'invalid_credentials',
            });
          }
          if (!user.confirmed) {
            return _json(400, <String, Object?>{
              'error_code': 'email_not_confirmed',
            });
          }
          final session = FakeSession(
            id: _uuid(),
            userId: user.id,
            name: '',
            kind: 'phone',
          );
          sessions[session.id] = session;
          return _json(200, _issueTokens(session));
        }
        if (grant == 'refresh_token') {
          refreshCalls++;
          if (refreshErrorCode != null) {
            return _json(400, <String, Object?>{
              'error_code': refreshErrorCode,
            });
          }
          final refresh = body['refresh_token'];
          final id = refresh is String ? refreshTokens[refresh] : null;
          final session = id == null ? null : sessions[id];
          if (session == null) {
            return _json(400, <String, Object?>{'error_code': 'invalid_grant'});
          }
          // The old refresh token stops working when a new one is issued.
          refreshTokens.remove(session.refreshToken);
          return _json(200, _issueTokens(session));
        }
        return _json(400, <String, Object?>{
          'error_code': 'unsupported_grant_type',
        });

      case '/auth/v1/user':
        final session = _sessionOf(request);
        if (session == null) {
          return _json(401, <String, Object?>{'error_code': 'invalid_token'});
        }
        final password = body['password'];
        if (password is String) {
          if (passwordErrorCode != null) {
            return _json(422, <String, Object?>{
              'error_code': passwordErrorCode,
            });
          }
          usersById[session.userId]?.password = password;
        }
        final user = usersById[session.userId]!;
        return _json(200, <String, Object?>{
          'id': user.id,
          'email': user.email,
        });

      case '/auth/v1/logout':
        final session = _sessionOf(request);
        if (session != null) {
          refreshTokens.remove(session.refreshToken);
          accessTokens.remove(session.accessToken);
          session.accessToken = '';
          session.refreshToken = '';
        }
        return http.StreamedResponse(const Stream.empty(), 204);
    }
    return _json(404, <String, Object?>{'message': 'not found'});
  }

  Map<String, Object?> _issueTokens(FakeSession session) {
    accessTokens.remove(session.accessToken);
    session.accessToken = _token('access');
    session.refreshToken = _token('refresh');
    session.expiresAt = _now().add(Duration(seconds: expiresInSeconds));
    accessTokens[session.accessToken] = session.id;
    refreshTokens[session.refreshToken] = session.id;
    final user = usersById[session.userId]!;
    return <String, Object?>{
      'access_token': session.accessToken,
      'token_type': 'bearer',
      'expires_in': expiresInSeconds,
      'refresh_token': session.refreshToken,
      'user': <String, Object?>{'id': user.id, 'email': user.email},
    };
  }

  FakeSession? _sessionOf(http.BaseRequest request) {
    final header =
        request.headers['Authorization'] ?? request.headers['authorization'];
    if (header == null || !header.toLowerCase().startsWith('bearer ')) {
      return null;
    }
    final token = header.substring(7).trim();
    final id = accessTokens[token];
    final session = id == null ? null : sessions[id];
    if (session == null) return null;
    if (!session.expiresAt.isAfter(_now())) return null;
    return session;
  }

  // -------------------------------------------------------------------
  // aurora_* functions

  Future<http.StreamedResponse> _rpc(
    String name,
    Map<String, Object?> body,
    http.BaseRequest request,
  ) async {
    final session = _sessionOf(request);
    if (session == null) {
      return _json(401, <String, Object?>{
        'message': 'signed_out',
        'code': 'PT401',
      });
    }
    if (name == 'hello') {
      if (session.removed) {
        return _json(410, <String, Object?>{
          'message': 'removed',
          'code': 'PT410',
        });
      }
      final rawName = body['p_name'];
      final rawKind = body['p_kind'];
      final kind =
          rawKind is String && (rawKind == 'phone' || rawKind == 'browser')
          ? rawKind
          : 'phone';
      final deviceName = rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : 'A device';
      if (!session.registered) {
        session
          ..name = deviceName.length > 60
              ? deviceName.substring(0, 60)
              : deviceName
          ..kind = kind
          ..registered = true
          ..seen = _now();
      }
      return _json(200, _stateOf(session.userId));
    }
    if (!session.registered) {
      return _json(403, <String, Object?>{
        'message': 'say_hello',
        'code': 'PT403',
      });
    }
    if (session.removed) {
      return _json(410, <String, Object?>{
        'message': 'removed',
        'code': 'PT410',
      });
    }
    if (session.seen.isBefore(_now().subtract(const Duration(minutes: 1)))) {
      session.seen = _now();
    }
    final userId = session.userId;
    switch (name) {
      case 'state':
        return _json(200, _stateOf(userId));

      case 'begin_epoch':
        final kdf = body['p_kdf'];
        final wrapped = body['p_wrapped'];
        if (wrapped is! String || wrapped.length > 400) {
          return _json(413, <String, Object?>{
            'message': 'too_big',
            'code': 'PT413',
          });
        }
        final encoded = jsonEncode(kdf);
        if (encoded.length > 400) {
          return _json(413, <String, Object?>{
            'message': 'too_big',
            'code': 'PT413',
          });
        }
        final map = epochs.putIfAbsent(userId, () => <int, FakeEpoch>{});
        map.removeWhere((_, epoch) => !epoch.live);
        var n = 0;
        for (final epoch in map.keys) {
          if (epoch > n) n = epoch;
        }
        n = max(n + 1, (_now().millisecondsSinceEpoch ~/ 1000) - 1750000000);
        map[n] = FakeEpoch(epoch: n, live: false, kdf: kdf, wrapped: wrapped)
          ..synced = _now();
        return _json(200, n);

      case 'commit_epoch':
        if (commitBehind) {
          return _json(409, <String, Object?>{
            'message': 'behind',
            'code': 'PT409',
          });
        }
        final pEpoch = body['p_epoch'];
        final seen = body['p_seen'];
        if (pEpoch is! int || seen is! int) {
          return _json(400, <String, Object?>{'message': 'bad_request'});
        }
        final map = epochs[userId] ?? <int, FakeEpoch>{};
        final epoch = map[pEpoch];
        if (epoch == null || epoch.live) {
          return _json(409, <String, Object?>{
            'message': 'epoch',
            'code': 'PT409',
          });
        }
        final old = liveEpoch(userId);
        if (old != null && old.head > seen) {
          return _json(409, <String, Object?>{
            'message': 'behind',
            'code': 'PT409',
          });
        }
        if (old != null) map.remove(old.epoch);
        epoch
          ..live = true
          ..synced = _now();
        if (failCommitEpochOnce) {
          failCommitEpochOnce = false;
          return _json(409, <String, Object?>{
            'message': 'epoch',
            'code': 'PT409',
          });
        }
        if (loseCommitAnswer) {
          loseCommitAnswer = false;
          loseAnswers = 1;
        }
        return _json(200, _stateOf(userId));

      case 'push':
        pushCalls++;
        if (failPushes > 0) {
          failPushes--;
          return _json(500, <String, Object?>{'message': 'server error'});
        }
        final pEpoch = body['p_epoch'];
        final rows = body['p_rows'];
        if (rows is! List || rows.length > 500) {
          return _json(413, <String, Object?>{
            'message': 'too_big',
            'code': 'PT413',
          });
        }
        final epoch = pEpoch is int
            ? (epochs[userId] ?? <int, FakeEpoch>{})[pEpoch]
            : null;
        if (epoch == null) {
          return _json(409, <String, Object?>{
            'message': 'epoch',
            'code': 'PT409',
          });
        }
        var head = epoch.head;
        var wrote = 0;
        final store = items.putIfAbsent(
          _key(userId, epoch.epoch),
          () => <String, FakeItem>{},
        );
        for (final raw in rows) {
          if (raw is! Map) {
            return _json(400, <String, Object?>{'message': 'bad_request'});
          }
          final k = raw['k'];
          final stamp = raw['s'];
          final rowBody = raw['b'];
          if (k is! String || stamp is! int || rowBody is! String) {
            return _json(400, <String, Object?>{'message': 'bad_request'});
          }
          if (stamp > _now().millisecondsSinceEpoch + 600000) {
            return _json(422, <String, Object?>{
              'message': 'clock',
              'code': 'PT422',
            });
          }
          final existing = store[k];
          if (existing == null || stamp > existing.stamp) {
            head++;
            store[k] = FakeItem(k: k, stamp: stamp, seq: head, body: rowBody);
            wrote++;
          }
        }
        epoch
          ..head = head
          ..synced = _now();
        return _json(200, <String, Object?>{
          'head': head,
          'wrote': wrote,
          'now': nowMs,
        });

      case 'pull':
        pullCalls++;
        final pEpoch = body['p_epoch'];
        final after = body['p_after'];
        final epoch = pEpoch is int
            ? (epochs[userId] ?? <int, FakeEpoch>{})[pEpoch]
            : null;
        if (epoch == null || !epoch.live) {
          return _json(409, <String, Object?>{
            'message': 'epoch',
            'code': 'PT409',
          });
        }
        final store = items[_key(userId, epoch.epoch)] ?? <String, FakeItem>{};
        final sorted = store.values.toList()
          ..sort((a, b) => a.seq.compareTo(b.seq));
        final out = <Map<String, Object?>>[];
        var bytes = 0;
        for (final item in sorted) {
          if (after is int && item.seq <= after) continue;
          if (out.length >= 1000) break;
          if (bytes >= 2000000) break;
          bytes += item.body.length;
          out.add(<String, Object?>{
            'k': item.k,
            's': item.stamp,
            'n': item.seq,
            'b': item.body,
          });
        }
        return _json(200, <String, Object?>{
          'head': epoch.head,
          'rows': out,
          'now': nowMs,
        });

      case 'devices':
        final list = <Map<String, Object?>>[];
        for (final other in sessions.values) {
          if (other.userId != userId || !other.registered || other.removed) {
            continue;
          }
          list.add(<String, Object?>{
            'id': other.id,
            'name': other.name.isEmpty ? 'A device' : other.name,
            'kind': other.kind,
            'seen': other.seen.millisecondsSinceEpoch,
            'me': other.id == session.id,
          });
        }
        list.sort((a, b) => (b['seen'] as int).compareTo(a['seen'] as int));
        return _json(200, list);

      case 'remove':
        final id = body['p_id'];
        for (final other in sessions.values) {
          if (other.userId != userId || other.removed) continue;
          if (id == null) {
            if (other.id == session.id) continue;
          } else if (other.id != id) {
            continue;
          }
          // Its sign-in ends too: it can't be made longer any more.
          other.removed = true;
          refreshTokens.remove(other.refreshToken);
        }
        return http.StreamedResponse(const Stream.empty(), 204);

      case 'delete_copy':
        epochs[userId]?.clear();
        return http.StreamedResponse(const Stream.empty(), 204);
    }
    return _json(404, <String, Object?>{'message': 'not found'});
  }

  Map<String, Object?> _stateOf(String userId) {
    final epoch = liveEpoch(userId);
    return <String, Object?>{
      'now': nowMs,
      'copy': epoch == null
          ? null
          : <String, Object?>{
              'epoch': epoch.epoch,
              'kdf': epoch.kdf,
              'wrapped': epoch.wrapped,
              'head': epoch.head,
              'synced': epoch.synced.millisecondsSinceEpoch,
            },
    };
  }

  http.StreamedResponse _json(int status, Object? body) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      headers: <String, String>{'content-type': 'application/json'},
      contentLength: bytes.length,
    );
  }
}
