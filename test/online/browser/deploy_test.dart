import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the online page has no inline script and loads nothing foreign', () {
    final String html = File('web_online/index.html').readAsStringSync();
    expect(html, contains('<title>Aurora</title>'));
    expect(html, contains('content="Aurora"'));
    expect(html.toLowerCase(), isNot(contains('wifi')));
    expect(html.toLowerCase(), isNot(contains('wi-fi')));
    expect(
      RegExp(
        r'<script(?![^>]*\bsrc=)[^>]*>',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
    );
    expect(
      RegExp(
        r'''(?:src|href)=["']https?://''',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
    );
    expect(html, contains('src="flutter_bootstrap.js"'));
    expect(html, contains('src="start.js"'));
  });

  test('the manifest title and description are Aurora only', () {
    final Map<String, Object?> manifest = jsonDecode(
      File('web_online/manifest.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(manifest['name'], 'Aurora');
    expect(manifest['short_name'], 'Aurora');
    expect(manifest['description'], 'Aurora');
    expect(jsonEncode(manifest).toLowerCase(), isNot(contains('wifi')));
  });

  test('a built page fits the CSP when the output is present', () {
    final File built = File('build/online/index.html');
    if (!built.existsSync()) {
      // The build is not part of the source tree; the source page above
      // already checks the same content.
      return;
    }
    final String html = built.readAsStringSync();
    expect(html, isNot(contains(r'$FLUTTER_BASE_HREF')));
    expect(html, contains('<base href="/">'));
    expect(
      RegExp(
        r'<script(?![^>]*\bsrc=)[^>]*>',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
    );
    expect(
      RegExp(
        r'''(?:src|href)=["']https?://''',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
    );
    final File vercel = File('build/online/vercel.json');
    expect(vercel.existsSync(), isTrue);
    expect(vercel.readAsStringSync(), isNot(contains('__SUPABASE_ORIGIN__')));
  });

  test('vercel.json carries the CSP and the caching rules', () {
    final String raw = File('online/vercel/vercel.json').readAsStringSync();
    expect(raw, contains('__SUPABASE_ORIGIN__'));
    final Map<String, Object?> config = jsonDecode(raw) as Map<String, Object?>;
    expect(config.containsKey('functions'), isFalse);
    final List<Object?> rewrites = config['rewrites']! as List<Object?>;
    expect(
      (rewrites.single! as Map<Object?, Object?>)['destination'],
      '/index.html',
    );

    final List<Object?> headers = config['headers']! as List<Object?>;
    final Map<String, String> all = <String, String>{};
    final Map<String, String> cache = <String, String>{};
    for (final Object? entry in headers) {
      final Map<Object?, Object?> map = entry! as Map<Object?, Object?>;
      final String source = map['source']! as String;
      for (final Object? header in map['headers']! as List<Object?>) {
        final Map<Object?, Object?> h = header! as Map<Object?, Object?>;
        if (source == '/(.*)') {
          all[h['key']! as String] = h['value']! as String;
        } else {
          cache[source] = h['value']! as String;
        }
      }
    }

    final String csp = all['Content-Security-Policy']!;
    expect(csp, contains("default-src 'self'"));
    expect(csp, contains("script-src 'self' 'wasm-unsafe-eval'"));
    expect(csp, contains("connect-src 'self' __SUPABASE_ORIGIN__"));
    expect(csp, contains("img-src 'self' data: blob:"));
    expect(csp, contains("style-src 'self' 'unsafe-inline'"));
    expect(csp, contains("font-src 'self'"));
    expect(csp, contains("worker-src 'self' blob:"));
    expect(csp, contains("frame-ancestors 'none'"));
    expect(csp, contains("base-uri 'self'"));
    expect(csp, contains("form-action 'none'"));
    expect(csp, contains("object-src 'none'"));
    expect(all['X-Content-Type-Options'], 'nosniff');
    expect(all['Referrer-Policy'], 'no-referrer');
    expect(all['X-Robots-Tag'], 'noindex');
    expect(all['Cross-Origin-Opener-Policy'], 'same-origin');
    expect(all['Strict-Transport-Security'], contains('max-age='));
    expect(all['Permissions-Policy'], contains('camera=()'));

    for (final String path in <String>[
      '/',
      '/index.html',
      '/main.dart.js',
      '/flutter_bootstrap.js',
      '/manifest.json',
      '/version.json',
    ]) {
      expect(cache[path], contains('no-cache'), reason: path);
    }
    for (final String path in <String>[
      '/sqlite3.wasm',
      '/canvaskit/(.*)',
      '/assets/(.*)',
    ]) {
      expect(cache[path], contains('max-age=86400'), reason: path);
    }
  });
}
