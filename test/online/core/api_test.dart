// The HTTP side: auth, tokens, refresh and the error mapping of schema.sql.
import 'dart:async';
import 'dart:convert';

import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_server.dart';

class MemoryTokenStore implements TokenStore {
  OnlineTokens? value;

  @override
  Future<OnlineTokens?> read() async => value;

  @override
  Future<void> save(OnlineTokens tokens) async => value = tokens;

  @override
  Future<void> clear() async => value = null;
}

/// Answers every request with 200 and the given body.
class RawClient extends http.BaseClient {
  RawClient(this.body, {this.status = 200});

  final String body;
  final int status;
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    await request.finalize().drain<void>();
    final bytes = utf8.encode(body);
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      contentLength: bytes.length,
    );
  }

  @override
  void close() {}
}

const String _email = 'sam@example.com';
const String _password = 'correct horse';
const String _redirect = 'https://aurora.app/confirm';

void main() {
  late FakeServer server;
  late MemoryTokenStore store;
  late OnlineApi api;

  setUp(() {
    server = FakeServer(now: () => DateTime.utc(2026, 12, 24, 9));
    store = MemoryTokenStore();
    api = OnlineApi(
      baseUrl: 'https://online.example.test/',
      publicKey: 'public-key',
      client: server,
      tokens: store,
      now: () => server.now,
      timeout: const Duration(seconds: 2),
    );
  });

  test('sign up, confirm, sign in, change password, sign out', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    expect(server.usersByEmail[_email]!.confirmed, isFalse);

    await expectLater(
      api.signIn(_email, _password),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.notConfirmed,
        ),
      ),
    );

    server.confirm(_email);
    await expectLater(
      api.signIn(_email, 'wrong password'),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.wrongLogin,
        ),
      ),
    );

    final tokens = await api.signIn(_email, _password);
    expect(tokens.userId, isNotEmpty);
    expect(store.value, isNotNull);
    expect(tokens.toString(), isNot(contains(tokens.accessToken)));
    expect(tokens.toString(), isNot(contains(tokens.refreshToken)));

    await api.hello('Phone', 'phone');
    await api.setPassword('a new password');
    await api.resend(_email, redirectTo: _redirect);
    await api.recover(_email, redirectTo: _redirect);
    await api.signOutLocal();
    expect(store.value, isNull);

    final old = server.usersByEmail[_email]!.password;
    expect(old, 'a new password');
    await api.signIn(_email, 'a new password');
    await api.hello('Phone', 'phone');
  });

  test(
    'a token is refreshed before it ends, once for several callers',
    () async {
      server.expiresInSeconds = 60;
      api = OnlineApi(
        baseUrl: 'https://online.example.test/',
        publicKey: 'public-key',
        client: server,
        tokens: store,
        now: () => server.now,
        timeout: const Duration(seconds: 2),
        refreshBefore: const Duration(seconds: 5),
      );
      await api.signUp(_email, _password, redirectTo: _redirect);
      server.confirm(_email);
      await api.signIn(_email, _password);
      await api.hello('Phone', 'phone');
      final first = store.value!;
      expect(first.expiresAt, server.now.add(const Duration(seconds: 60)));

      server.advance(const Duration(seconds: 56));
      final results = await Future.wait([
        api.state(),
        api.state(),
        api.state(),
      ]);
      expect(results, hasLength(3));
      expect(server.refreshCalls, 1);
      expect(store.value!.accessToken, isNot(first.accessToken));
      expect(store.value!.expiresAt.isAfter(server.now), isTrue);
    },
  );

  test('a 401 refreshes once and tries again', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    await api.hello('Phone', 'phone');
    final access = store.value!.accessToken;
    server.accessTokens.remove(access);

    final state = await api.state();
    expect(state.now, server.nowMs);
    expect(server.refreshCalls, 1);
    expect(store.value!.accessToken, isNot(access));
  });

  test('a refused refresh is signed out, a server fault is not', () async {
    server.expiresInSeconds = 5;
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    await api.hello('Phone', 'phone');

    // Server fault while refreshing: service, tokens kept.
    server.advance(const Duration(seconds: 10));
    server.failWith500 = true;
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );
    expect(store.value, isNotNull);
    server.failWith500 = false;

    // Refused refresh token.
    server.refreshTokens.remove(store.value!.refreshToken);
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.signedOut,
        ),
      ),
    );
    expect(store.value, isNull);
  });

  test('offline and a timeout are offline', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    await api.hello('Phone', 'phone');

    server.offline = true;
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.offline,
        ),
      ),
    );
    server.offline = false;

    server.delay = const Duration(milliseconds: 300);
    final quick = OnlineApi(
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      client: server,
      tokens: store,
      now: () => server.now,
      timeout: const Duration(milliseconds: 30),
    );
    await expectLater(
      quick.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.offline,
        ),
      ),
    );
    server.delay = null;
  });

  test('data functions come back as typed results', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    final state = await api.hello('Phone', 'phone');
    expect(state.copy, isNull);

    final kdf = KdfInfo(
      rounds: kOnlineKdfMinRounds,
      salt: List<int>.generate(16, (i) => i),
    );
    final epoch = await api.beginEpoch(kdf, 'wrapped');
    final pushed = await api.push(epoch, const [
      OnlinePushedRow(k: 'k1', stamp: 100, body: 'b1'),
    ]);
    expect(pushed.wrote, 1);
    final committed = await api.commitEpoch(epoch, 0);
    expect(committed.copy!.epoch, epoch);
    expect(committed.copy!.head, pushed.head);

    final pushed2 = await api.push(epoch, [
      OnlinePushedRow(k: 'k1', stamp: 200, body: 'b2'),
      OnlinePushedRow(k: 'k2', stamp: 50, body: 'b3'),
    ]);
    expect(pushed2.wrote, 2);
    final pulled = await api.pull(epoch, 0);
    expect(pulled.rows.map((r) => r.k), ['k1', 'k2']);
    expect(pulled.rows.first.stamp, 200);
    expect(pulled.rows.first.seq, greaterThan(0));

    await api.hello('Laptop', 'browser');
    final devices = await api.devices();
    expect(devices, hasLength(1));
    expect(devices.single.me, isTrue);
    expect(devices.single.name, 'Phone');
    await api.removeDevice(null);
    await api.deleteCopy();
    expect(server.liveEpoch(store.value!.userId), isNull);
  });

  test('removed, say_hello, epoch, behind, clock and 429', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    final state = await api.hello('Phone', 'phone');
    expect(state.copy, isNull);

    // say_hello before the device is named.
    final secondStore = MemoryTokenStore();
    final second = OnlineApi(
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      client: server,
      tokens: secondStore,
      now: () => server.now,
    );
    await second.signIn(_email, _password);
    await expectLater(second.state(), throwsA(isA<OnlineSayHelloException>()));
    await second.hello('Laptop', 'browser');

    // clock: a stamp too far ahead is refused.
    final kdf = KdfInfo(
      rounds: kOnlineKdfMinRounds,
      salt: List<int>.generate(16, (i) => i),
    );
    final epoch = await api.beginEpoch(kdf, 'wrapped');
    await api.commitEpoch(epoch, 0);
    await expectLater(
      api.push(epoch, [
        OnlinePushedRow(k: 'k1', stamp: server.nowMs + 601000, body: 'b1'),
      ]),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.clock,
        ),
      ),
    );

    // epoch: the live epoch is gone.
    server.removeLiveEpoch(store.value!.userId);
    await expectLater(api.pull(epoch, 0), throwsA(isA<OnlineEpochException>()));
    await expectLater(
      api.push(epoch, const []),
      throwsA(isA<OnlineEpochException>()),
    );

    // behind: a new epoch whose commit names an old head.
    final newEpoch = await api.beginEpoch(kdf, 'wrapped2');
    server.epochs[store.value!.userId]![newEpoch]!.live = true;
    server.epochs[store.value!.userId]![newEpoch]!.head = 10;
    final behindEpoch = await api.beginEpoch(kdf, 'wrapped3');
    server.epochs[store.value!.userId]![newEpoch]!.live = true;
    await expectLater(
      api.commitEpoch(behindEpoch, 0),
      throwsA(isA<OnlineBehindException>()),
    );

    // removed: another device signed this one out.
    server.removeSession(server.sessions.values.first.id);
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.signedOut,
        ),
      ),
    );

    // 429 too many tries.
    final secondEpochApi = OnlineApi(
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      client: _StatusClient(429, '{"error_code":"too_many_tries"}'),
      tokens: store,
      now: () => server.now,
    );
    await expectLater(
      secondEpochApi.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.tooManyTries,
        ),
      ),
    );
  });

  test('5xx and nonsense answers are service', () async {
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    await api.hello('Phone', 'phone');

    server.failWith500 = true;
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );
    server.failWith500 = false;

    final nonsense = OnlineApi(
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      client: RawClient('not json'),
      tokens: store,
      now: () => server.now,
    );
    await expectLater(
      nonsense.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );

    final wrongShape = OnlineApi(
      baseUrl: 'https://online.example.test',
      publicKey: 'public-key',
      client: RawClient('{"hello":"there"}'),
      tokens: store,
      now: () => server.now,
    );
    await expectLater(
      wrongShape.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );
  });

  test(
    'resend carries the redirect and a same password is not an outage',
    () async {
      await api.signUp(_email, _password, redirectTo: _redirect);
      server.confirm(_email);
      await api.signIn(_email, _password);

      await api.resend(_email, redirectTo: 'https://aurora.app/again');
      expect(server.lastResendRedirect, 'https://aurora.app/again');

      server.passwordErrorCode = 'same_password';
      await expectLater(
        api.setPassword('same as login'),
        throwsA(
          isA<OnlineException>().having(
            (e) => e.problem,
            'problem',
            OnlineProblem.samePassword,
          ),
        ),
      );
      server.passwordErrorCode = null;
    },
  );

  test('a refresh 400 only signs out for a revoked token code', () async {
    server.expiresInSeconds = 5;
    await api.signUp(_email, _password, redirectTo: _redirect);
    server.confirm(_email);
    await api.signIn(_email, _password);
    await api.hello('Phone', 'phone');
    await api.state();
    server.advance(const Duration(seconds: 10));

    server.refreshErrorCode = 'unexpected_server_code';
    await expectLater(
      api.state(),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.service,
        ),
      ),
    );
    expect(store.value, isNotNull);

    final kept = store.value!;
    for (final code in <String>[
      'refresh_token_not_found',
      'refresh_token_already_used',
      'session_expired',
      'session_not_found',
      'user_not_found',
      'user_banned',
      'invalid_grant',
    ]) {
      store.value = kept;
      server.refreshErrorCode = code;
      await expectLater(
        api.state(),
        throwsA(
          isA<OnlineException>().having(
            (e) => e.problem,
            'problem',
            OnlineProblem.signedOut,
          ),
        ),
      );
      expect(store.value, isNull);
    }
    server.refreshErrorCode = null;
  });
}

class _StatusClient extends http.BaseClient {
  _StatusClient(this.status, this.body);

  final int status;
  final String body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().drain<void>();
    final bytes = utf8.encode(body);
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      contentLength: bytes.length,
    );
  }

  @override
  void close() {}
}
