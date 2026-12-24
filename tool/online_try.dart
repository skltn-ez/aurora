/// A local Aurora online you can open in a browser.
///
/// Build first with the same address the server listens on, for example
/// `http://127.0.0.1:8787` for AURORA_ONLINE_URL, then run
/// `dart run tool/online_try.dart 8787`. It serves `build/online/` with the
/// Vercel headers and answers the auth and rpc calls from the fake server.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import '../test/online/core/fake_server.dart';

const String _email = 'try@example.com';
const String _password = 'try password 24';
const String _passphrase = 'try passphrase 24';
const int _rounds = 1000000;

Future<void> main(List<String> args) async {
  final int port = args.isEmpty ? 8787 : int.tryParse(args.first) ?? 8787;
  final String address = 'http://127.0.0.1:$port';

  final FakeServer fake = FakeServer();
  await _seed(fake, address);

  final HttpServer server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    port,
  );
  stdout.writeln('Aurora online is at $address/');
  stdout.writeln('Email: $_email');
  stdout.writeln('Password: $_password');
  stdout.writeln('Passphrase: $_passphrase');
  await for (final HttpRequest request in server) {
    try {
      if (_isApi(request.uri.path)) {
        await _api(fake, port, request);
      } else {
        await _static(request);
      }
    } catch (e) {
      request.response.statusCode = 500;
      request.response.write('Local error: $e');
      await request.response.close();
    }
  }
}

String _b64url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

List<int> _random(int length) {
  final Random random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}

Future<void> _seed(FakeServer server, String address) async {
  const String userId = 'try-user';
  final FakeUser user = FakeUser(
    id: userId,
    email: _email,
    password: _password,
    confirmed: true,
  );
  server.usersByEmail[_email] = user;
  server.usersById[userId] = user;

  final List<int> salt = _random(16);
  final List<int> dataKey = _random(32);
  final Pbkdf2 pbkdf2 = Pbkdf2.hmacSha256(iterations: _rounds, bits: 32 * 8);
  final List<int> kek = await (await pbkdf2.deriveKey(
    secretKey: SecretKey(utf8.encode(_passphrase.trim())),
    nonce: salt,
  )).extractBytes();

  final List<int> wrapNonce = _random(12);
  final SecretBox wrapBox = await AesGcm.with256bits().encrypt(
    dataKey,
    secretKey: SecretKey(kek),
    nonce: wrapNonce,
    aad: utf8.encode('aurora/1/wrap/$userId'),
  );
  final String wrapped = _b64url(wrapBox.concatenation());
  final Map<String, Object?> kdf = <String, Object?>{
    'v': 1,
    'alg': 'pbkdf2-sha256',
    'rounds': _rounds,
    'salt': _b64url(salt),
  };

  final Future<List<int>> rowsKeyFuture = _hkdf(dataKey, 'aurora/1/rows');
  final Future<List<int>> namesKeyFuture = _hkdf(dataKey, 'aurora/1/names');
  final List<int> rowsKey = await rowsKeyFuture;
  final List<int> namesKey = await namesKeyFuture;

  final Mac nameMac = await Hmac.sha256().calculateMac(<int>[
    ...utf8.encode('tasks'),
    0,
    ...utf8.encode('try-task'),
  ], secretKey: SecretKey(namesKey));
  final String k = _b64url(nameMac.bytes);

  final int stamp = server.nowMs;
  final String text = _pad(
    jsonEncode(<String, Object?>{
      'v': 6,
      't': 'tasks',
      'p': <Object?>['try-task'],
      'd': <String, Object?>{
        'id': 'try-task',
        'title': 'Try Aurora online',
        'day': '2026-12-24',
        'time_minutes': null,
        'time_zone': null,
        'reminder_lead_minutes': 0,
        'repeat': '',
        'group_id': null,
        'done': false,
        'source': 'user',
        'created_at_utc': '2026-12-24T00:00:00Z',
        'updated_at_utc': '2026-12-24T00:00:00Z',
      },
    }),
  );
  final SecretBox rowBox = await AesGcm.with256bits().encrypt(
    utf8.encode(text),
    secretKey: SecretKey(rowsKey),
    nonce: _random(12),
    aad: utf8.encode('aurora/1/row/$userId/1/$k/$stamp'),
  );
  final String body = _b64url(rowBox.concatenation());

  server.epochs[userId] = <int, FakeEpoch>{
    1: FakeEpoch(epoch: 1, live: true, kdf: kdf, wrapped: wrapped)
      ..head = 1
      ..synced = server.now,
  };
  server.items['$userId/1'] = <String, FakeItem>{
    k: FakeItem(k: k, stamp: stamp, seq: 1, body: body),
  };
}

Future<List<int>> _hkdf(List<int> dataKey, String info) async {
  final Hkdf hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  final SecretKeyData derived = await hkdf.deriveKey(
    secretKey: SecretKey(dataKey),
    nonce: const <int>[],
    info: utf8.encode(info),
  );
  return derived.extractBytes();
}

String _pad(String text) {
  final int length = utf8.encode(text).length;
  final int padded = ((length + 255) ~/ 256) * 256;
  if (padded == length) return text;
  return text + ' ' * (padded - length);
}

bool _isApi(String path) =>
    path.startsWith('/auth/v1/') || path.startsWith('/rest/v1/rpc/aurora_');

Future<void> _api(FakeServer fake, int port, HttpRequest request) async {
  final String body = await utf8.decoder.bind(request).join();
  final http.Request outbound = http.Request(
    request.method,
    Uri.parse('http://127.0.0.1:$port${request.uri}'),
  );
  request.headers.forEach((String name, List<String> values) {
    outbound.headers[name] = values.join(', ');
  });
  if (body.isNotEmpty) outbound.body = body;
  final http.StreamedResponse response = await fake.send(outbound);
  request.response.statusCode = response.statusCode;
  response.headers.forEach((String name, String value) {
    request.response.headers.set(name, value);
  });
  request.response.add(await response.stream.toBytes());
  await request.response.close();
}

Future<void> _static(HttpRequest request) async {
  String path = Uri.decodeComponent(request.uri.path);
  if (path.startsWith('/')) path = path.substring(1);
  if (path.isEmpty) path = 'index.html';
  File file = File('build/online/$path');
  if (!file.existsSync() || FileSystemEntity.isDirectorySync(file.path)) {
    file = File('build/online/index.html');
    path = 'index.html';
  }
  if (!file.existsSync()) {
    request.response.statusCode = 404;
    request.response.write('Run tool/build_online.dart first.');
    await request.response.close();
    return;
  }
  request.response.headers.set('Content-Type', _contentType(path));
  _securityHeaders().forEach((String key, String value) {
    request.response.headers.set(key, value);
  });
  request.response.headers.set('Cache-Control', _cacheControl(path));
  request.response.add(file.readAsBytesSync());
  await request.response.close();
}

Map<String, String> _securityHeaders() {
  final File config = File('build/online/vercel.json');
  if (config.existsSync()) {
    try {
      final Object? decoded = jsonDecode(config.readAsStringSync());
      final Map<String, String>? headers = _firstHeaders(decoded);
      if (headers != null) return headers;
    } catch (_) {
      // Fall through to the template.
    }
  }
  final File template = File('online/vercel/vercel.json');
  if (template.existsSync()) {
    final String text = template.readAsStringSync().replaceAll(
      '__SUPABASE_ORIGIN__',
      'http://127.0.0.1',
    );
    try {
      final Map<String, String>? headers = _firstHeaders(jsonDecode(text));
      if (headers != null) return headers;
    } catch (_) {
      // No headers.
    }
  }
  return const <String, String>{};
}

Map<String, String>? _firstHeaders(Object? decoded) {
  if (decoded is! Map || decoded['headers'] is! List) return null;
  for (final Object? entry in decoded['headers'] as List<Object?>) {
    if (entry is! Map || entry['source'] != '/(.*)') continue;
    final Object? headers = entry['headers'];
    if (headers is! List) continue;
    return <String, String>{
      for (final Object? header in headers)
        if (header is Map &&
            header['key'] is String &&
            header['value'] is String)
          header['key'] as String: header['value'] as String,
    };
  }
  return null;
}

String _cacheControl(String path) {
  const Set<String> noCache = <String>{
    'index.html',
    'main.dart.js',
    'flutter_bootstrap.js',
    'manifest.json',
    'version.json',
    'version.txt',
  };
  if (noCache.contains(path)) return 'no-cache, no-store, must-revalidate';
  if (path == 'sqlite3.wasm' ||
      path.startsWith('canvaskit/') ||
      path.startsWith('assets/')) {
    return 'public, max-age=86400';
  }
  return 'no-cache';
}

String _contentType(String path) {
  if (path.endsWith('.html')) return 'text/html; charset=utf-8';
  if (path.endsWith('.js')) return 'text/javascript; charset=utf-8';
  if (path.endsWith('.json')) return 'application/json; charset=utf-8';
  if (path.endsWith('.wasm')) return 'application/wasm';
  if (path.endsWith('.png')) return 'image/png';
  if (path.endsWith('.ico')) return 'image/x-icon';
  if (path.endsWith('.ttf')) return 'font/ttf';
  if (path.endsWith('.css')) return 'text/css; charset=utf-8';
  if (path.endsWith('.txt')) return 'text/plain; charset=utf-8';
  return 'application/octet-stream';
}
