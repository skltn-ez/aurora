import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late LinkEnv env;

  setUp(() async {
    env = LinkEnv();
    await env.start();
  });

  tearDown(() async {
    await env.dispose();
  });

  String origin() => 'http://127.0.0.1:${env.port}';
  String pairOrigin() => 'http://192.168.1.24:${env.port}';

  Future<String> pairToken() async {
    final RawReply reply = await rawHttp(
      env.port,
      'POST',
      '/link/pair',
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Origin': pairOrigin(),
      },
      body: jsonEncode(<String, Object?>{
        'code': env.host.state.code,
        'agent': '',
      }),
    );
    expect(reply.status, 200);
    return jsonDecode(reply.text)['token'] as String;
  }

  Future<RawSocket> connectWs(
    String token, {
    String version = '1.0.0',
    String? withOrigin,
  }) async {
    final WebSocket socket = await WebSocket.connect(
      'ws://127.0.0.1:${env.port}/link/live',
      protocols: <String>[kLinkProtocol, token],
      headers: <String, Object>{'Origin': withOrigin ?? origin()},
    );
    final RawSocket raw = RawSocket(socket);
    socket.add(jsonEncode(<String, Object?>{'version': version}));
    return raw;
  }

  test('a socket needs the right Origin', () async {
    final String token = await pairToken();
    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${env.port}/link/live',
        protocols: <String>[kLinkProtocol, token],
        headers: <String, Object>{'Origin': 'http://evil.example:${env.port}'},
      ),
      throwsA(isA<WebSocketException>()),
    );
    final RawSocket ok = await connectWs(token);
    await ok.waitFor((Map<String, Object?> m) => m['ok'] == true);
    await ok.socket.close();
  });

  test('an unknown computer never gets a socket', () async {
    final String token = await pairToken();
    final Uri live = Uri.parse('ws://127.0.0.1:${env.port}/link/live');
    for (final List<String>? protocols in <List<String>?>[
      null,
      <String>[kLinkProtocol],
      <String>[kLinkProtocol, 'nope'],
      <String>[token],
      <String>[token, kLinkProtocol],
      <String>[kLinkProtocol, 'nope', token],
    ]) {
      await expectLater(
        WebSocket.connect(
          '$live',
          protocols: protocols,
          headers: <String, Object>{'Origin': origin()},
        ),
        throwsA(isA<WebSocketException>()),
        reason: '$protocols',
      );
    }
  });

  test('messages are never compressed', () async {
    final String token = await pairToken();
    final RawReply reply = await rawHttp(
      env.port,
      'GET',
      '/link/live',
      headers: <String, String>{
        'Origin': pairOrigin(),
        'Upgrade': 'websocket',
        'Connection': 'Upgrade',
        'Sec-WebSocket-Version': '13',
        'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==',
        'Sec-WebSocket-Extensions': 'permessage-deflate',
        'Sec-WebSocket-Protocol': '$kLinkProtocol, $token',
      },
    ).timeout(const Duration(seconds: 12));
    expect(reply.status, 101);
    expect(reply.header('sec-websocket-extensions'), isNull);
    // The token itself is never sent back.
    expect(reply.header('sec-websocket-protocol'), kLinkProtocol);
  });

  test('the check says whether a computer is known', () async {
    final String token = await pairToken();
    Future<int> check(String sent, {String? from}) async => (await rawHttp(
      env.port,
      'POST',
      '/link/check',
      headers: <String, String>{
        'Origin': from ?? pairOrigin(),
        'Authorization': 'Bearer $sent',
      },
      body: '',
    )).status;
    expect(await check(token), 200);
    expect(await check('nope'), 401);
    expect(await check(token, from: 'http://evil.example'), 403);
    await env.host.remove(env.host.state.computers.single.id);
    expect(await check(token), 401);
  });

  test('a different version is 4406', () async {
    final String token = await pairToken();
    final RawSocket wrongVersion = await connectWs(token, version: '0.9');
    await wrongVersion.closed();
    expect(wrongVersion.socket.closeCode, 4406);
  });

  test('a first message is needed', () async {
    final String token = await pairToken();
    final WebSocket socket = await WebSocket.connect(
      'ws://127.0.0.1:${env.port}/link/live',
      protocols: <String>[kLinkProtocol, token],
      headers: <String, Object>{'Origin': origin()},
    );
    final RawSocket raw = RawSocket(socket);
    await raw.closed();
    expect(socket.closeCode, 4401);
  });

  test('at most eight sockets', () async {
    final List<RawSocket> sockets = <RawSocket>[];
    for (int i = 0; i < 8; i++) {
      final String token = await pairToken();
      final RawSocket socket = await connectWs(token);
      await socket.waitFor((Map<String, Object?> m) => m['ok'] == true);
      sockets.add(socket);
    }
    final String ninth = await pairToken();
    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${env.port}/link/live',
        protocols: <String>[kLinkProtocol, ninth],
        headers: <String, Object>{'Origin': origin()},
      ),
      throwsA(isA<WebSocketException>()),
    );
    for (final RawSocket socket in sockets) {
      await socket.socket.close();
    }
  });

  test('a message over 16 MB closes the socket', () async {
    final String token = await pairToken();
    final RawSocket socket = await connectWs(token);
    await socket.waitFor((Map<String, Object?> m) => m['ok'] == true);
    socket.socket.add('x' * (16 * 1024 * 1024 + 1));
    await socket.closed().timeout(const Duration(seconds: 10));
    expect(socket.socket.closeCode, 1009);
  });

  group('removing, turning off and reconnecting', () {
    test('remove closes the computer with 4401 and forgets it', () async {
      final MemoryLinkMemory memory = MemoryLinkMemory();
      final LinkClient client = env.client(memory: memory);
      await client.connect(env.host.state.code!);
      await waitFor(() => client.state.stage == BrowserLinkStage.connected);
      final String id = env.host.state.computers.single.id;
      await env.host.remove(id);
      await waitFor(() => client.state.stage == BrowserLinkStage.off);
      expect(memory.token, isNull);
      expect(env.host.state.computers, isEmpty);
      expect(client.session, isNull);
    });

    test('turn off closes the computer with 4410', () async {
      final MemoryLinkMemory memory = MemoryLinkMemory();
      final LinkClient client = env.client(memory: memory);
      await client.connect(env.host.state.code!);
      await waitFor(() => client.state.stage == BrowserLinkStage.connected);
      await env.host.turnOff();
      await waitFor(() => client.state.stage == BrowserLinkStage.off);
      expect(memory.token, isNull);
      expect(env.host.state.on, isFalse);
      // Turning the link off never closes the phone's database.
      final rows = await env.db.customSelect('SELECT 1 AS one').get();
      expect(rows.single.read<int>('one'), 1);
    });

    test('disconnect tells the phone to forget this computer', () async {
      final MemoryLinkMemory memory = MemoryLinkMemory();
      final LinkClient client = env.client(memory: memory);
      await client.connect(env.host.state.code!);
      await waitFor(() => client.state.stage == BrowserLinkStage.connected);
      expect(env.host.state.computers, hasLength(1));
      await client.disconnect();
      expect(client.state.stage, BrowserLinkStage.code);
      expect(memory.token, isNull);
      await waitFor(() => env.host.state.computers.isEmpty);
    });

    test('a dropped socket reconnects with a new session', () async {
      final LinkClient client = env.client();
      final List<LinkSession?> sessions = <LinkSession?>[];
      final StreamSubscription<LinkSession?> sub = client.watchSession().listen(
        sessions.add,
      );
      addTearDown(sub.cancel);
      await client.connect(env.host.state.code!);
      await waitFor(() => client.state.stage == BrowserLinkStage.connected);
      final LinkSession first = client.session!;

      await env.host.dropConnectionsForTest();
      await waitFor(() => client.state.stage == BrowserLinkStage.lost);
      await waitFor(
        () =>
            client.state.stage == BrowserLinkStage.connected &&
            client.session != null,
      );
      expect(identical(client.session, first), isFalse);
      expect(sessions.where((LinkSession? s) => s == null), isNotEmpty);
      expect(sessions.where((LinkSession? s) => s != null).length, 2);
    });
  });

  group('address and idle', () {
    test('no Wi-Fi still turns on and looks again', () async {
      final LinkEnv noWifi = LinkEnv();
      addTearDown(noWifi.dispose);
      noWifi.addresses.clear();
      await noWifi.start();
      expect(noWifi.host.state.on, isTrue);
      expect(noWifi.host.state.problem, LinkProblem.noWifi);
      expect(noWifi.host.state.address, isNull);

      noWifi.addresses.add('192.168.1.24');
      noWifi.now = noWifi.now.add(const Duration(seconds: 10));
      await waitFor(
        () => noWifi.host.state.address == '192.168.1.24:${noWifi.port}',
      );
      expect(noWifi.host.state.problem, isNull);

      noWifi.addresses
        ..clear()
        ..add('10.0.0.7');
      noWifi.now = noWifi.now.add(const Duration(seconds: 10));
      await waitFor(
        () => noWifi.host.state.address == '10.0.0.7:${noWifi.port}',
      );
    });

    test(
      'idle off turns the link off after an hour with nobody open',
      () async {
        env.idleOff = true;
        // Someone is open, so time passing does not matter.
        final String token = await pairToken();
        final RawSocket socket = await connectWs(token);
        await socket.waitFor((Map<String, Object?> m) => m['ok'] == true);
        env.now = env.now.add(const Duration(hours: 2));
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(env.host.state.on, isTrue);
        await socket.socket.close();
        await waitFor(() => env.host.state.computers.every((c) => !c.open));

        // The idle clock restarts when the last computer closes.
        env.now = env.now.add(const Duration(minutes: 59));
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(env.host.state.on, isTrue);

        env.now = env.now.add(const Duration(minutes: 2));
        await waitFor(() => !env.host.state.on);
      },
    );

    test('idle off false leaves the link on', () async {
      env.idleOff = false;
      env.now = env.now.add(const Duration(hours: 3));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(env.host.state.on, isTrue);
    });
  });
}

final class RawSocket {
  RawSocket(this.socket) {
    socket.listen(
      (Object? data) {
        if (data is String) {
          try {
            final Object? decoded = jsonDecode(data);
            if (decoded is Map) {
              messages.add(decoded.cast<String, Object?>());
            }
          } catch (_) {}
        }
      },
      onError: (Object _) {},
      onDone: () {
        if (!_done.isCompleted) _done.complete();
      },
    );
  }

  final WebSocket socket;
  final List<Map<String, Object?>> messages = <Map<String, Object?>>[];
  final Completer<void> _done = Completer<void>();

  Future<void> closed() => _done.future;

  Future<void> waitFor(bool Function(Map<String, Object?> m) test) async {
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!messages.any(test)) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('message not seen');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }
}
