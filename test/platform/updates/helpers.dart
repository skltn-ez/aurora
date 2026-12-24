import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// A scripted [http.Client]: every request goes to [handler].
class FakeHttpClient extends http.BaseClient {
  FakeHttpClient(this.handler);

  Future<http.StreamedResponse> Function(http.Request request) handler;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final typed = request as http.Request;
    requests.add(typed);
    return handler(typed);
  }
}

/// A [http.StreamedResponse] over a single in-memory body.
http.StreamedResponse streamResponse(
  int status,
  List<int> body, {
  Map<String, String>? headers,
}) => http.StreamedResponse(
  Stream.value(body),
  status,
  headers: headers ?? const {},
  contentLength: body.length,
);

/// A streamed response whose body arrives in [chunks] with [delay] between
/// them, for progress and cancel tests.
http.StreamedResponse chunkedResponse(
  List<List<int>> chunks, {
  int status = 200,
  Map<String, String>? headers,
  Duration delay = Duration.zero,
}) {
  final stream = () async* {
    for (final chunk in chunks) {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      yield chunk;
    }
  }();
  final total = chunks.fold<int>(0, (sum, c) => sum + c.length);
  return http.StreamedResponse(
    stream,
    status,
    headers: headers ?? {'content-length': '$total'},
    contentLength: total,
  );
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// An `aurora-update.json` body published beside a release.
Map<String, dynamic> updateJson({
  String version = '1.1.0',
  int? size = 1024,
  String notes = 'Dark mode\nFaster today',
}) => {
  'schema': 1,
  'version': version,
  'apk': 'aurora-$version.apk',
  'sha256': 'aurora-$version.apk.sha256',
  'size': ?size,
  'notes': notes,
};

/// A redirect to the release page for [version].
http.StreamedResponse releaseRedirect(
  String version, {
  String repo = 'skltn-ez/aurora',
  String? location,
}) => streamResponse(
  302,
  [],
  headers: {
    'location': location ?? 'https://github.com/$repo/releases/tag/v$version',
  },
);

/// A GitHub `releases/latest` JSON body.
Map<String, dynamic> releaseJson({
  String version = '1.1.0',
  String? tag,
  bool draft = false,
  bool prerelease = false,
  String notes = 'Dark mode\n- Faster today',
  bool withSha256 = true,
}) {
  final tagName = tag ?? 'v$version';
  final assets = <Map<String, dynamic>>[
    {
      'name': 'aurora-$version.apk',
      'browser_download_url':
          'https://github.com/skltn-ez/aurora/releases/'
          'download/$tagName/aurora-$version.apk',
      'size': 1024,
    },
  ];
  if (withSha256) {
    assets.add({
      'name': 'aurora-$version.apk.sha256',
      'browser_download_url':
          'https://github.com/skltn-ez/aurora/releases/'
          'download/$tagName/aurora-$version.apk.sha256',
      'size': 64,
    });
  }
  return {
    'tag_name': tagName,
    'name': 'Aurora $version',
    'body': notes,
    'draft': draft,
    'prerelease': prerelease,
    'assets': assets,
  };
}

http.StreamedResponse jsonResponse(
  Map<String, dynamic> body, {
  int status = 200,
}) => streamResponse(
  status,
  utf8.encode(jsonEncode(body)),
  headers: {'content-type': 'application/json'},
);

/// Scripted native side: canned package info, flags and a record of calls.
class FakeNative implements UpdateNative {
  ApkSignature? installed = const ApkSignature(
    packageName: 'com.skltn.aurora',
    versionName: '0.1.0',
    versionCode: 1,
    signerSha256: 'aa',
  );

  /// What inspectApk reports for the downloaded file.
  ApkSignature? archive = const ApkSignature(
    packageName: 'com.skltn.aurora',
    versionName: '1.1.0',
    versionCode: 2,
    signerSha256: 'aa',
  );

  bool canInstall = true;
  bool wifi = true;
  Object? inspectError;
  final List<String> launched = [];
  int openSettingsCalls = 0;

  @override
  Future<ApkSignature?> inspectApk(String apkPath) async {
    if (inspectError != null) throw inspectError!;
    return archive;
  }

  @override
  Future<ApkSignature?> installedApp() async => installed;

  @override
  Future<bool> canInstallUnknownApps() async => canInstall;

  @override
  Future<bool> isOnWifi() async => wifi;

  @override
  Future<void> openInstallSettings() async => openSettingsCalls++;

  @override
  Future<void> launchInstall(String apkPath) async => launched.add(apkPath);
}

/// A temp directory that deletes itself.
Future<Directory> tempDir() => Directory.systemTemp.createTemp('aurora_upd');

Future<void> deleteDir(Directory dir) async {
  if (await dir.exists()) await dir.delete(recursive: true);
}
