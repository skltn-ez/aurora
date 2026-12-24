import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/aurora_database.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_host.dart';

class MemoryLinkMemory implements LinkMemory {
  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String token) async {
    this.token = token;
  }

  @override
  Future<void> clearToken() async {
    token = null;
  }
}

/// A scripted AI agent for the phone side of the link.
final class FakeAgent implements AiAgent {
  Future<RemoteOutcome<AiUnderstanding>> Function(
    AiRequest request,
    AiCancelToken? cancel,
    Duration? limit,
  )?
  onUnderstand;

  Future<RemoteOutcome<PhotoReading>> Function(
    Uint8List bytes,
    PhotoKind kind,
    AiCancelToken? cancel,
  )?
  onReadPhoto;

  List<AiService> services = <AiService>[AiService.claude];

  final List<AiRequest> requests = <AiRequest>[];
  final List<Uint8List> photos = <Uint8List>[];
  final List<bool> orders = <bool>[];

  @override
  Future<RemoteOutcome<AiUnderstanding>> understand(
    AiRequest request, {
    AiCancelToken? cancel,
    Duration? limit,
  }) async {
    requests.add(request);
    final handler = onUnderstand;
    if (handler != null) return handler(request, cancel, limit);
    return const RemoteAnswered<AiUnderstanding>(
      AiService.claude,
      AiUnderstanding(text: 'From the phone'),
    );
  }

  @override
  Future<RemoteOutcome<PhotoReading>> readPhoto(
    Uint8List rawImage,
    PhotoKind kind, {
    required DateTime today,
    String currency = 'Rs',
    AiCancelToken? cancel,
  }) async {
    photos.add(rawImage);
    final handler = onReadPhoto;
    if (handler != null) return handler(rawImage, kind, cancel);
    return const RemoteAnswered<PhotoReading>(
      AiService.claude,
      PhotoUnrecognised('Not food'),
    );
  }

  @override
  Future<List<AiService>> order([
    RemoteOptions? options,
    bool photo = false,
  ]) async {
    orders.add(photo);
    return services;
  }
}

Future<void> waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 8),
  String? reason,
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException(reason ?? 'condition not met');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// One running phone link plus everything a test needs to drive it.
final class LinkEnv {
  LinkEnv({
    DateTime? now,
    this.firstMessageTimeout = const Duration(seconds: 2),
    AiAgent? ai,
  }) : now = now ?? DateTime(2026, 12, 24, 10),
       aiOverride = ai;

  final Duration firstMessageTimeout;
  final AiAgent? aiOverride;

  DateTime now;
  final AuroraDatabase db = AuroraDatabase.memory();
  late final LinkHost host;
  late int port;
  bool idleOff = false;
  final FakeAgent agent = FakeAgent();
  final List<LinkCalendar> calendars = <LinkCalendar>[
    const LinkCalendar(id: 'c1', name: 'Work', colour: 0xFF112233),
  ];
  final List<String> addresses = <String>['192.168.1.24'];
  final Map<String, ({List<int> bytes, String type})> assets =
      <String, ({List<int> bytes, String type})>{
        'index.html': (
          bytes: utf8.encode('<!doctype html><title>Aurora</title>'),
          type: 'text/html; charset=utf-8',
        ),
        'main.dart.js': (
          bytes: List<int>.filled(4096, 97),
          type: 'application/javascript',
        ),
        'aurora.wasm': (
          bytes: <int>[0, 97, 115, 109, 1, 0, 0, 0],
          type: 'application/wasm',
        ),
        'manifest.json': (
          bytes: utf8.encode('{"name":"Aurora"}'),
          type: 'application/json',
        ),
      };

  final List<LinkClient> _clients = <LinkClient>[];

  Future<void> start() async {
    host = LinkHost(
      db: db,
      loadAsset: (String path) async => assets[path],
      version: '1.0.0',
      ai: aiOverride ?? agent,
      calendars: () async => calendars,
      idleOff: () async => idleOff,
      clock: () => now,
      random: Random(11),
      addresses: () async => addresses,
      allowLoopbackHost: true,
      tick: const Duration(milliseconds: 20),
      wifiEvery: const Duration(milliseconds: 40),
      firstMessageTimeout: firstMessageTimeout,
    );
    await host.turnOn();
    port = host.boundPort;
  }

  Uri baseFor() => Uri.parse('http://127.0.0.1:$port');

  LinkClient client({MemoryLinkMemory? memory}) {
    final LinkClient client = LinkClient(
      base: baseFor(),
      version: '1.0.0',
      memory: memory ?? MemoryLinkMemory(),
      clock: () => now,
      retryDelays: const <Duration>[
        Duration(milliseconds: 30),
        Duration(milliseconds: 50),
      ],
    );
    _clients.add(client);
    return client;
  }

  Future<void> dispose() async {
    for (final LinkClient client in _clients) {
      try {
        await client.disconnect();
      } catch (_) {}
    }
    await host.turnOff();
    await db.close();
  }
}

final class RawReply {
  RawReply(this.status, this.headers, this.body);

  final int status;
  final Map<String, String> headers;
  final List<int> body;

  String get text => utf8.decode(body);

  String? header(String name) => headers[name.toLowerCase()];
}

/// Sends one raw HTTP/1.1 request: needed to try a Host or Origin a browser
/// would never send.
Future<RawReply> rawHttp(
  int port,
  String method,
  String path, {
  String? host,
  Map<String, String> headers = const <String, String>{},
  String? body,
}) async {
  final Socket socket = await Socket.connect('127.0.0.1', port);
  final String hostHeader = host ?? '192.168.1.24:$port';
  final List<int> payload = body == null ? <int>[] : utf8.encode(body);
  final StringBuffer head = StringBuffer()
    ..write('$method $path HTTP/1.1\r\n')
    ..write('Host: $hostHeader\r\n')
    ..write('Connection: close\r\n');
  if (body != null) {
    head.write('Content-Length: ${payload.length}\r\n');
  }
  headers.forEach((String key, String value) {
    head.write('$key: $value\r\n');
  });
  head.write('\r\n');
  socket.add(utf8.encode(head.toString()));
  if (payload.isNotEmpty) socket.add(payload);
  await socket.flush();
  final List<int> raw = <int>[];
  await for (final List<int> chunk in socket) {
    raw.addAll(chunk);
  }
  await socket.close();

  int split = -1;
  for (int i = 0; i + 3 < raw.length; i++) {
    if (raw[i] == 13 &&
        raw[i + 1] == 10 &&
        raw[i + 2] == 13 &&
        raw[i + 3] == 10) {
      split = i;
      break;
    }
  }
  final String headText = split < 0
      ? utf8.decode(raw, allowMalformed: true)
      : utf8.decode(raw.sublist(0, split), allowMalformed: true);
  final List<int> bodyBytes = split < 0 ? <int>[] : raw.sublist(split + 4);
  final List<String> lines = headText.split('\r\n');
  final int status = lines.isEmpty ? 0 : int.parse(lines.first.split(' ')[1]);
  final Map<String, String> headerMap = <String, String>{};
  for (final String line in lines.skip(1)) {
    final int colon = line.indexOf(':');
    if (colon < 0) continue;
    headerMap[line.substring(0, colon).toLowerCase()] = line
        .substring(colon + 1)
        .trim();
  }
  return RawReply(status, headerMap, bodyBytes);
}
