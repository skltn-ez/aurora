import 'dart:convert';
import 'dart:io';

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

  Future<RawReply> pair(
    String code, {
    String? origin,
    String? host,
    String? body,
  }) => rawHttp(
    env.port,
    'POST',
    '/link/pair',
    host: host,
    headers: <String, String>{
      'Content-Type': 'application/json',
      'Origin': origin ?? 'http://192.168.1.24:${env.port}',
    },
    body: body ?? jsonEncode(<String, Object?>{'code': code, 'agent': ''}),
  );

  group('serving the web build', () {
    test('index and headers in every reply, without CORS', () async {
      final RawReply reply = await rawHttp(env.port, 'GET', '/');
      expect(reply.status, 200);
      expect(reply.text, contains('Aurora'));
      expect(reply.header('content-type'), 'text/html; charset=utf-8');
      expect(reply.header('x-content-type-options'), 'nosniff');
      expect(reply.header('x-frame-options'), 'DENY');
      expect(reply.header('referrer-policy'), 'no-referrer');
      expect(reply.header('cross-origin-resource-policy'), 'same-origin');
      final String csp = reply.header('content-security-policy')!;
      expect(csp, contains("default-src 'self'"));
      expect(csp, contains("script-src 'self' 'wasm-unsafe-eval'"));
      expect(csp, contains("style-src 'self' 'unsafe-inline'"));
      expect(csp, contains("img-src 'self' blob: data:"));
      expect(csp, contains("font-src 'self' data:"));
      expect(csp, contains("connect-src 'self' ws://192.168.1.24:${env.port}"));
      expect(csp, contains("frame-ancestors 'none'"));
      expect(csp, contains("base-uri 'self'"));
      expect(reply.header('cache-control'), 'no-cache');
      expect(reply.header('etag'), isNotNull);
      for (final String name in reply.headers.keys) {
        expect(name.startsWith('access-control-'), isFalse, reason: name);
      }
    });

    test('HEAD has the headers and no body', () async {
      final RawReply reply = await rawHttp(env.port, 'HEAD', '/main.dart.js');
      expect(reply.status, 200);
      expect(reply.body, isEmpty);
      expect(reply.header('etag'), isNotNull);
      expect(reply.header('x-content-type-options'), 'nosniff');
    });

    test('ETag gives 304', () async {
      final RawReply first = await rawHttp(env.port, 'GET', '/');
      final String etag = first.header('etag')!;
      final RawReply second = await rawHttp(
        env.port,
        'GET',
        '/',
        headers: <String, String>{'If-None-Match': etag},
      );
      expect(second.status, 304);
      expect(second.header('etag'), etag);
      expect(second.header('x-frame-options'), 'DENY');
    });

    test('gzip for js, json, wasm and html when accepted', () async {
      for (final String path in <String>[
        '/',
        '/main.dart.js',
        '/manifest.json',
        '/aurora.wasm',
      ]) {
        final RawReply reply = await rawHttp(
          env.port,
          'GET',
          path,
          headers: <String, String>{'Accept-Encoding': 'gzip, deflate'},
        );
        expect(reply.status, 200, reason: path);
        expect(reply.header('content-encoding'), 'gzip', reason: path);
        expect(reply.header('vary'), 'Accept-Encoding', reason: path);
        final List<int> plain = gzip.decode(reply.body);
        expect(plain, isNotEmpty, reason: path);
      }
    });

    test('no gzip when the browser does not accept it', () async {
      final RawReply reply = await rawHttp(env.port, 'GET', '/main.dart.js');
      expect(reply.header('content-encoding'), isNull);
      expect(reply.body.length, 4096);
    });

    test('an unknown path and every path trick are 404', () async {
      for (final String path in <String>[
        '/nope.js',
        '/..%2findex.html',
        '/%2findex.html',
        '/main.dart.js/..%2f..%2findex.html',
        '/..%5cindex.html',
        '//index.html',
        '/assets/index.html',
      ]) {
        final RawReply reply = await rawHttp(env.port, 'GET', path);
        expect(reply.status, 404, reason: path);
        expect(reply.header('x-content-type-options'), 'nosniff');
      }
    });

    test('a wrong Host is refused before anything else', () async {
      final RawReply reply = await rawHttp(
        env.port,
        'GET',
        '/',
        host: 'evil.example:${env.port}',
      );
      expect(reply.status, 421);
      expect(reply.text, isEmpty);
      final RawReply local = await rawHttp(
        env.port,
        'GET',
        '/',
        host: '127.0.0.1:${env.port}',
      );
      expect(local.status, 200);
    });

    test('POST to a web path is 405', () async {
      final RawReply reply = await rawHttp(env.port, 'POST', '/');
      expect(reply.status, 405);
    });
  });

  group('pairing', () {
    test('needs the right Origin and Host', () async {
      final String code = env.host.state.code!;
      final RawReply badOrigin = await pair(
        code,
        origin: 'http://evil.example:${env.port}',
      );
      expect(badOrigin.status, 403);
      expect(badOrigin.header('content-type'), startsWith('application/json'));
      expect(badOrigin.text, contains('error'));

      final RawReply badHost = await pair(
        code,
        host: 'evil.example:${env.port}',
      );
      expect(badHost.status, 421);
    });

    test('a wrong code is 403 and a right one is a token', () async {
      final String code = env.host.state.code!;
      final String wrong = code == '123456' ? '000000' : '123456';
      final RawReply no = await pair(wrong);
      expect(no.status, 403);
      expect(jsonDecode(no.text), <String, Object?>{'error': 'code'});

      final RawReply yes = await pair(code);
      expect(yes.status, 200);
      final Map<String, Object?> body = (jsonDecode(yes.text) as Map)
          .cast<String, Object?>();
      expect(body.keys, <String>['token']);
      expect((body['token']! as String).length, greaterThanOrEqualTo(42));
      expect(env.host.state.computers, hasLength(1));
      expect(env.host.state.computers.single.name, 'A computer');
      expect(env.host.state.code, isNot(code));
    });

    test(
      'the computer name comes from the user agent, never its text',
      () async {
        for (final (String ua, String expected) in <(String, String)>[
          (
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/120.0 Safari/537.36',
            'Chrome on Windows',
          ),
          (
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
                'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17 '
                'Safari/605.1.15',
            'Safari on Mac',
          ),
          (
            'Mozilla/5.0 (X11; Linux x86_64; rv:121.0) Gecko/20100101 '
                'Firefox/121.0',
            'Firefox on Linux',
          ),
          (
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/120.0 Safari/537.36 Edg/120.0',
            'Edge on Windows',
          ),
          ('something else entirely', 'A computer'),
        ]) {
          final String code = env.host.state.code!;
          final RawReply response = await rawHttp(
            env.port,
            'POST',
            '/link/pair',
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Origin': 'http://192.168.1.24:${env.port}',
              'User-Agent': ua,
            },
            body: jsonEncode(<String, Object?>{'code': code, 'agent': ''}),
          );
          expect(response.status, 200, reason: ua);
          final LinkedComputer added = env.host.state.computers.last;
          expect(added.name, expected, reason: ua);
          expect(added.name, isNot(contains('Mozilla')));
        }
      },
    );

    test('five wrong tries pause for 30 seconds, then double', () async {
      final String wrong = env.host.state.code == '000000'
          ? '111111'
          : '000000';
      for (int i = 0; i < 5; i++) {
        final RawReply reply = await pair(wrong);
        expect(reply.status, 403, reason: 'try ${i + 1}');
      }
      final RawReply waiting = await pair(env.host.state.code!);
      expect(waiting.status, 429);
      final Map<String, Object?> waitBody = (jsonDecode(waiting.text) as Map)
          .cast<String, Object?>();
      expect(waitBody['error'], 'wait');
      expect(waitBody['seconds'], 30);

      env.now = env.now.add(const Duration(seconds: 31));
      for (int i = 0; i < 5; i++) {
        final RawReply reply = await pair(wrong);
        expect(reply.status, 403, reason: 'second try ${i + 1}');
      }
      final RawReply again = await pair(env.host.state.code!);
      expect(again.status, 429);
      expect((jsonDecode(again.text) as Map)['seconds'], 60);
    });

    test('a code expires after five minutes', () async {
      final String old = env.host.state.code!;
      env.now = env.now.add(kLinkCodeLife + const Duration(seconds: 1));
      final RawReply reply = await pair(old);
      expect(reply.status, 403);
      expect(env.host.state.code, isNot(old));
      final RawReply fresh = await pair(env.host.state.code!);
      expect(fresh.status, 200);
    });

    test('a body over 2 KB is refused', () async {
      final String big = jsonEncode(<String, Object?>{
        'code': env.host.state.code,
        'agent': 'x' * 3000,
      });
      final RawReply reply = await pair(env.host.state.code!, body: big);
      expect(reply.status, 413);
    });

    test('a pause bumps the wait field for everyone', () async {
      // Two different wrong codes share the one pause.
      final String wrong = env.host.state.code == '000000'
          ? '111111'
          : '000000';
      for (int i = 0; i < 4; i++) {
        expect((await pair(wrong)).status, 403);
      }
      expect((await pair(wrong)).status, 403);
      final RawReply one = await pair(wrong);
      final RawReply two = await pair(wrong);
      expect(one.status, 429);
      expect(two.status, 429);
      expect(one.text, two.text);
    });
  });
}
