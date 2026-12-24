import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/link/web_bundle.dart';
import 'package:aurora/web_app/wiring.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/io.dart';

import 'support.dart';

/// Sits between browser and phone and can go silent without closing, the way
/// Wi-Fi does when a phone walks out of range.
final class SilentWire {
  late final ServerSocket _server;
  bool silent = false;
  int get port => _server.port;

  Future<void> start(int target) async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((Socket a) async {
      final Socket b = await Socket.connect('127.0.0.1', target);
      void pipe(Socket from, Socket to) => from.listen(
        (Uint8List d) {
          if (!silent) to.add(d);
        },
        onError: (Object _) {},
        onDone: to.destroy,
      );
      pipe(a, b);
      pipe(b, a);
    });
  }

  Future<void> stop() => _server.close();
}

void main() {
  late LinkEnv env;

  setUp(() async {
    env = LinkEnv();
    await env.start();
  });
  tearDown(() => env.dispose());

  test('a silent connection counts as lost and comes back by itself', () async {
    final SilentWire wire = SilentWire();
    await wire.start(env.port);
    addTearDown(wire.stop);
    final LinkClient client = LinkClient(
      base: env.baseFor(),
      version: '1.0.0',
      memory: MemoryLinkMemory(),
      pulse: const Duration(milliseconds: 40),
      pulseLimit: const Duration(milliseconds: 200),
      retryDelays: const <Duration>[Duration(milliseconds: 30)],
      connectSocket: (Uri uri, List<String> protocols) =>
          IOWebSocketChannel.connect(
            uri.replace(port: wire.port),
            protocols: protocols,
            headers: <String, String>{
              'Origin': 'http://127.0.0.1:${env.port}',
              'Host': '127.0.0.1:${env.port}',
            },
            connectTimeout: const Duration(milliseconds: 300),
          ),
    );
    addTearDown(client.disconnect);
    await client.connect(env.host.state.code!);
    expect(client.state.stage, BrowserLinkStage.connected);
    // Answered pulses keep it open.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(client.state.stage, BrowserLinkStage.connected);

    wire.silent = true;
    await waitFor(() => client.state.stage == BrowserLinkStage.lost);
    expect(client.session, isNull);
    wire.silent = false;
    await waitFor(() => client.state.stage == BrowserLinkStage.connected);
  });

  test('a phone that refuses the socket is tried again', () async {
    int tries = 0;
    final LinkClient client = LinkClient(
      base: env.baseFor(),
      version: '1.0.0',
      memory: MemoryLinkMemory(),
      retryDelays: const <Duration>[Duration(milliseconds: 20)],
      connectSocket: (Uri uri, List<String> protocols) {
        tries++;
        return IOWebSocketChannel.connect(
          tries < 3 ? uri.replace(port: 1) : uri,
          protocols: protocols,
          headers: <String, String>{'Origin': 'http://127.0.0.1:${env.port}'},
        );
      },
    );
    addTearDown(client.disconnect);
    await client.connect(env.host.state.code!);
    await waitFor(
      () => client.state.stage == BrowserLinkStage.connected,
      timeout: const Duration(seconds: 20),
    );
    expect(tries, 3);
  });

  test('disconnecting never shows "off", and a later drop retries', () async {
    final LinkClient client = env.client();
    final List<BrowserLinkStage> seen = <BrowserLinkStage>[];
    final StreamSubscription<BrowserLinkState> sub = client.watch().listen(
      (BrowserLinkState s) => seen.add(s.stage),
    );
    addTearDown(sub.cancel);
    await client.connect(env.host.state.code!);
    await client.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(seen, isNot(contains(BrowserLinkStage.off)));
    expect(seen, isNot(contains(BrowserLinkStage.lost)));

    await client.connect(env.host.state.code!);
    await env.host.dropConnectionsForTest();
    await waitFor(() => client.state.stage == BrowserLinkStage.lost);
    await waitFor(() => client.state.stage == BrowserLinkStage.connected);
  });

  test('files in folders are served', () async {
    env.assets['assets/fonts/a.ttf'] = (bytes: <int>[1, 2], type: 'font/ttf');
    final RawReply reply = await rawHttp(
      env.port,
      'GET',
      '/assets/fonts/a.ttf',
    );
    expect(reply.status, 200);
    for (final String bad in <String>[
      '/assets/.secret',
      '/assets//a.ttf',
      '/assets/',
    ]) {
      expect((await rawHttp(env.port, 'GET', bad)).status, 404, reason: bad);
    }
  });

  test('the packed pages come out as they went in', () {
    final Map<String, List<int>> files = <String, List<int>>{
      'index.html': '<p>hi</p>'.codeUnits,
      'canvaskit/chromium/canvaskit.wasm': List<int>.generate(
        5000,
        (int i) => i % 251,
      ),
      'empty.txt': <int>[],
    };
    final Uint8List packed = packWebBundle(files);
    // An asset is often a view into a larger buffer.
    final Uint8List wide = Uint8List(packed.length + 7)..setAll(7, packed);
    final WebBundle bundle = WebBundle(ByteData.sublistView(wide, 7));
    expect(bundle.paths.toSet(), files.keys.toSet());
    for (final String path in files.keys) {
      expect(bundle.read(path)!.bytes, files[path], reason: path);
    }
    expect(bundle.read('nope'), isNull);
    expect(
      bundle.read('canvaskit/chromium/canvaskit.wasm')!.type,
      'application/wasm',
    );
  });

  test('the assistant in the browser writes to the phone', () async {
    final LinkClient client = env.client();
    await client.connect(env.host.state.code!);
    final LinkedSession session = LinkedSession(
      client.session!,
      AppClock(clock: () => env.now),
    );
    final Future<List<Task>> onPhone = env.db
        .select(env.db.tasks)
        .watch()
        .firstWhere((List<Task> t) => t.isNotEmpty);
    await TaskRepository(
      session.db,
      session.clock,
    ).createTask(title: 'Buy milk', day: '2026-12-24');
    expect((await onPhone).single.title, 'Buy milk');
    expect((await session.calendars.first).single.name, 'Work');
    await session.close();
    // The phone keeps its database.
    expect(await env.db.select(env.db.tasks).get(), hasLength(1));
  });
}
