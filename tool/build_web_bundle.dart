/// Builds the browser version and packs it into the phone app's assets.
///
///     dart run tool/build_web_bundle.dart
///
/// Run it before every `flutter build apk`. The page and the phone carry the
/// same version text, so an old page in a browser notices and reloads.
library;

import 'dart:io';

import 'package:aurora/link/web_bundle.dart';

/// Needed only for debugging, or for engines this build does not use.
bool _leaveOut(String path) =>
    path.endsWith('.symbols') ||
    path.endsWith('.map') ||
    path.startsWith('canvaskit/skwasm') ||
    path.startsWith('canvaskit/wimp') ||
    path.startsWith('canvaskit/webparagraph/') ||
    path == 'flutter_service_worker.js' ||
    path.startsWith('.') ||
    // An earlier bundle must not end up inside the next one.
    path.startsWith('assets/assets/web/');

Future<void> main(List<String> args) async {
  final Directory out = Directory('assets/web');
  for (final String name in <String>['aurora_web.bin', 'version.txt']) {
    final File old = File('${out.path}/$name');
    if (old.existsSync()) old.deleteSync();
  }
  final String app = File('pubspec.yaml')
      .readAsLinesSync()
      .firstWhere((String l) => l.startsWith('version:'))
      .substring('version:'.length)
      .trim();
  final String version = '$app-${DateTime.now().millisecondsSinceEpoch}';
  final Process build = await Process.start(
    'flutter',
    <String>[
      'build',
      'web',
      '--release',
      '--target=lib/main_web.dart',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
      '--pwa-strategy=none',
      '--dart-define=AURORA_WEB_VERSION=$version',
      ...args,
    ],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final int code = await build.exitCode;
  if (code != 0) exit(code);

  final Directory web = Directory('build/web');
  final Map<String, List<int>> files = <String, List<int>>{};
  for (final FileSystemEntity e in web.listSync(recursive: true)) {
    if (e is! File) continue;
    final String path = e.path
        .replaceAll(r'\', '/')
        .substring('build/web/'.length);
    if (!_leaveOut(path)) files[path] = e.readAsBytesSync();
  }
  final List<int> packed = packWebBundle(files);
  File('${out.path}/aurora_web.bin').writeAsBytesSync(packed);
  File('${out.path}/version.txt').writeAsStringSync(version);
  stdout.writeln(
    'Packed ${files.length} files, '
    '${(packed.length / 1048576).toStringAsFixed(1)} MB, version $version',
  );
}
