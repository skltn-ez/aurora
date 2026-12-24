/// Builds the Aurora online page into `build/online/`.
///
///     dart run tool/build_online.dart \
///       AURORA_ONLINE_URL=https://project.supabase.co \
///       AURORA_ONLINE_KEY=anon-key \
///       AURORA_ONLINE_ADDRESS=aurora.example.com
///
/// The key must be the public (anon) key. A secret key or a service_role
/// token is refused. The build keeps sqlite3.wasm and everything else on its
/// own address and writes the Vercel headers with the Supabase address in the
/// Content-Security-Policy.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String _sqliteSha256 =
    'e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9';
const String _supabasePlaceholder = '__SUPABASE_ORIGIN__';

Future<void> main(List<String> args) async {
  final Map<String, String> values = _parseArguments(args);
  final String url = values['AURORA_ONLINE_URL'] ?? '';
  final String key = values['AURORA_ONLINE_KEY'] ?? '';
  final String address = values['AURORA_ONLINE_ADDRESS'] ?? '';
  if (url.isEmpty || key.isEmpty || address.isEmpty) {
    stderr.writeln(
      'Missing values. Pass AURORA_ONLINE_URL=..., AURORA_ONLINE_KEY=... and '
      'AURORA_ONLINE_ADDRESS=..., or --url/--key/--address.',
    );
    exit(2);
  }
  if (_isSecretKey(key)) {
    stderr.writeln(
      'That key is a secret or service_role key. The page needs the public '
      'anon key.',
    );
    exit(2);
  }

  final String origin = _originOf(url);
  final Directory out = Directory('build/online');
  if (out.existsSync()) out.deleteSync(recursive: true);

  final Process build = await Process.start(
    'flutter',
    <String>[
      'build',
      'web',
      '--release',
      '--target=lib/main_online.dart',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
      '--pwa-strategy=none',
      '--csp',
      '--output=build/online',
      '--dart-define=AURORA_ONLINE_URL=$url',
      '--dart-define=AURORA_ONLINE_KEY=$key',
      '--dart-define=AURORA_ONLINE_ADDRESS=$address',
    ],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final int code = await build.exitCode;
  if (code != 0) exit(code);
  if (!out.existsSync()) {
    stderr.writeln('Flutter did not write build/online.');
    exit(1);
  }

  _writeOnlinePage(out);
  _writeVercelConfig(out, origin);
  await _copySqlite3(out);
  _removeUnused(out);
  stdout.writeln('Aurora online is ready in ${out.path}/');
}

/// Drops what this page never loads: the copy the phone serves on Wi-Fi, the
/// other drawing engines and the debug symbols.
void _removeUnused(Directory out) {
  final Directory wifi = Directory('${out.path}/assets/assets/web');
  if (wifi.existsSync()) wifi.deleteSync(recursive: true);
  final Directory engine = Directory('${out.path}/canvaskit');
  if (!engine.existsSync()) return;
  const Set<String> kept = <String>{
    'canvaskit.js',
    'canvaskit.wasm',
    'chromium',
  };
  for (final FileSystemEntity item in engine.listSync()) {
    final String name = item.uri.pathSegments.lastWhere(
      (String part) => part.isNotEmpty,
    );
    if (!kept.contains(name)) item.deleteSync(recursive: true);
  }
  for (final FileSystemEntity item in out.listSync(recursive: true)) {
    if (item is! File) continue;
    if (item.path.endsWith('.symbols') || item.path.endsWith('.map')) {
      item.deleteSync();
    }
  }
}

bool _isSecretKey(String key) {
  if (key.startsWith('sb_secret_')) return true;
  final List<String> parts = key.split('.');
  if (parts.length != 3) return false;
  try {
    final String payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final Object? decoded = jsonDecode(payload);
    return decoded is Map && decoded['role'] == 'service_role';
  } catch (_) {
    return false;
  }
}

Map<String, String> _parseArguments(List<String> args) {
  final Map<String, String> out = <String, String>{};
  for (int i = 0; i < args.length; i++) {
    String arg = args[i];
    if (arg.startsWith('--')) arg = arg.substring(2);
    String name;
    String value;
    final int equals = arg.indexOf('=');
    if (equals >= 0) {
      name = arg.substring(0, equals);
      value = arg.substring(equals + 1);
    } else {
      if (i + 1 >= args.length) {
        stderr.writeln('Missing a value for $arg.');
        exit(2);
      }
      name = arg;
      value = args[++i];
    }
    out[_canonical(name)] = value;
  }
  return out;
}

String _canonical(String name) {
  final String upper = name.replaceAll('-', '_').toUpperCase();
  if (upper == 'URL' || upper == 'SUPABASE_URL') return 'AURORA_ONLINE_URL';
  if (upper == 'KEY' || upper == 'ANON_KEY') return 'AURORA_ONLINE_KEY';
  if (upper == 'ADDRESS' || upper == 'HOST') return 'AURORA_ONLINE_ADDRESS';
  return upper;
}

String _originOf(String url) {
  final Uri uri = Uri.parse(url.contains('://') ? url : 'https://$url');
  final String scheme = uri.scheme.isEmpty ? 'https' : uri.scheme;
  final String host = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  return '$scheme://$host';
}

void _writeOnlinePage(Directory out) {
  for (final String name in <String>['index.html', 'manifest.json']) {
    final File source = File('web_online/$name');
    if (!source.existsSync()) {
      stderr.writeln('Missing web_online/$name.');
      exit(1);
    }
    final String text = source.readAsStringSync();
    File('${out.path}/$name').writeAsStringSync(
      name == 'index.html' ? text.replaceAll(r'$FLUTTER_BASE_HREF', '/') : text,
    );
  }
  final File worker = File('${out.path}/flutter_service_worker.js');
  if (worker.existsSync()) worker.deleteSync();
}

void _writeVercelConfig(Directory out, String origin) {
  final File template = File('online/vercel/vercel.json');
  if (!template.existsSync()) {
    stderr.writeln('Missing online/vercel/vercel.json.');
    exit(1);
  }
  final String text = template.readAsStringSync().replaceAll(
    _supabasePlaceholder,
    origin,
  );
  File('${out.path}/vercel.json').writeAsStringSync(text);
}

Future<void> _copySqlite3(Directory out) async {
  final File packageConfig = File('.dart_tool/package_config.json');
  if (!packageConfig.existsSync()) {
    stderr.writeln('Run flutter pub get first: no package_config.json.');
    exit(1);
  }
  final Object? decoded = jsonDecode(packageConfig.readAsStringSync());
  Uri? driftRoot;
  if (decoded is Map && decoded['packages'] is List) {
    for (final Object? item in decoded['packages'] as List<Object?>) {
      if (item is Map && item['name'] == 'drift') {
        final Object? root = item['rootUri'];
        if (root is String) {
          final Uri configured = Uri.parse(root);
          driftRoot = configured.isAbsolute
              ? configured
              : packageConfig.uri.resolve(root);
        }
      }
    }
  }
  if (driftRoot == null) {
    stderr.writeln('drift is not in package_config.json.');
    exit(1);
  }
  final String root = driftRoot.toString();
  final File wasm = File.fromUri(
    Uri.parse(
      root.endsWith('/')
          ? '${root}extension/devtools/build/sqlite3.wasm'
          : '$root/extension/devtools/build/sqlite3.wasm',
    ),
  );
  if (!wasm.existsSync()) {
    stderr.writeln('sqlite3.wasm is missing from the drift package.');
    exit(1);
  }
  final List<int> bytes = wasm.readAsBytesSync();
  final String digest = sha256.convert(bytes).toString();
  if (digest != _sqliteSha256) {
    stderr.writeln(
      'sqlite3.wasm has sha256 $digest, not $_sqliteSha256. Refusing to '
      'ship a different file.',
    );
    exit(1);
  }
  File('${out.path}/sqlite3.wasm').writeAsBytesSync(bytes);
}
