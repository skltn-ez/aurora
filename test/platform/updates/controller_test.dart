import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  const apkBytes = [10, 20, 30, 40, 50, 60];
  final apkHash = sha256.convert(apkBytes).toString();

  late Directory dir;
  late FakeNative native;
  late FakeHttpClient http;
  late List<UpdateState> seen;
  late UpdateController controller;

  /// Serves the release JSON plus apk/sha256 downloads.
  void serveRelease({
    int status = 200,
    Map<String, dynamic>? release,
    List<int> apkBody = apkBytes,
    String? shaBody,
  }) {
    http.handler = (request) async {
      final path = request.url.path;
      if (path.endsWith('/aurora-update.json')) {
        if (status != 200) return streamResponse(status, []);
        return jsonResponse(release ?? updateJson(version: '1.1.0'));
      }
      if (path.endsWith('/releases/latest')) {
        return streamResponse(status, []);
      }
      if (path.endsWith('.sha256')) {
        return streamResponse(
          200,
          utf8.encode(shaBody ?? '$apkHash  aurora-1.1.0.apk\n'),
        );
      }
      return streamResponse(200, apkBody);
    };
  }

  UpdateController build({bool Function()? wifiOnly}) {
    final client = http;
    return UpdateController(
      checker: UpdateChecker(client: client, userAgent: 'aurora-test'),
      downloader: ApkDownloader(
        client: client,
        directory: Directory('${dir.path}/updates'),
      ),
      native: native,
      currentVersion: '0.1.0',
      wifiOnly: wifiOnly ?? (() => false),
      clock: () => DateTime.utc(2026, 12, 22, 12),
    );
  }

  setUp(() async {
    dir = await tempDir();
    native = FakeNative();
    seen = [];
    http = FakeHttpClient((_) async => throw StateError('no handler set'));
    serveRelease();
    controller = build();
    controller.addListener(() => seen.add(controller.state));
  });

  tearDown(() async {
    controller.dispose();
    await deleteDir(dir);
  });

  test('starts idle with the current version', () {
    expect(controller.state, isA<UpdateIdle>());
    expect((controller.state as UpdateIdle).currentVersion, '0.1.0');
    expect(controller.checkDue(DateTime.utc(2026, 12, 22)), isTrue);
  });

  test('check with no release goes up to date', () async {
    serveRelease(status: 404);
    await controller.checkForUpdates();
    expect(controller.state, isA<UpdateUpToDate>());
    expect(controller.lastCheckedAt, isNotNull);
    expect(seen.map((s) => s.runtimeType), contains(UpdateChecking));
  });

  test('check without internet fails, retry checks again', () async {
    http.handler = (_) async => throw const SocketException('down');
    await controller.checkForUpdates();
    final failed = controller.state as UpdateFailed;
    expect(failed.reason, isA<UpdateNoInternet>());

    serveRelease();
    await controller.retry();
    expect(controller.state, isA<UpdateFound>());
  });

  test('full flow: found, download, verify, permission, install', () async {
    await controller.checkForUpdates();
    expect(controller.state, isA<UpdateFound>());
    final found = controller.state as UpdateFound;
    expect(found.info.versionName, '1.1.0');
    expect(found.info.noteLines, ['Dark mode', 'Faster today']);

    native.canInstall = false;
    await controller.download();
    // Downloading and Verifying are transient; the listener saw them.
    expect(seen.whereType<UpdateDownloading>(), isNotEmpty);
    expect(seen.whereType<UpdateVerifying>(), isNotEmpty);
    expect(controller.state, isA<UpdateReadyToInstall>());

    await controller.install();
    expect(controller.state, isA<UpdateNeedsPermission>());

    await controller.openInstallSettings();
    expect(native.openSettingsCalls, 1);

    native.canInstall = true;
    await controller.install();
    // The installer opened; the state stays readyToInstall so a cancelled
    // install can be retried without downloading again.
    expect(controller.state, isA<UpdateReadyToInstall>());
    expect(native.launched, hasLength(1));
    expect(native.launched.single, endsWith('aurora-1.1.0.apk'));
    expect(await File(native.launched.single).exists(), isTrue);
  });

  test('ready to install when permission is already granted', () async {
    await controller.checkForUpdates();
    await controller.download();
    expect(controller.state, isA<UpdateReadyToInstall>());
    await controller.install();
    expect(controller.state, isA<UpdateReadyToInstall>());
    expect(native.launched, hasLength(1));
  });

  test('install can be retried without downloading again', () async {
    await controller.checkForUpdates();
    await controller.download();
    await controller.install();
    expect(controller.state, isA<UpdateReadyToInstall>());
    final requests = http.requests.length;

    // The user cancelled the system installer: install() again just opens
    // it again — no new release check, no new download.
    await controller.install();
    expect(controller.state, isA<UpdateReadyToInstall>());
    expect(native.launched, hasLength(2));
    expect(http.requests.length, requests);
  });

  test('a missing apk file sends the flow back to found', () async {
    await controller.checkForUpdates();
    await controller.download();
    final path = (controller.state as UpdateReadyToInstall).filePath;
    await File(path).delete();

    await controller.install();
    expect(controller.state, isA<UpdateFound>());
    expect(native.launched, isEmpty);
  });

  test(
    'a tampered apk file is refused and sends the flow back to found',
    () async {
      await controller.checkForUpdates();
      await controller.download();
      final path = (controller.state as UpdateReadyToInstall).filePath;
      await File(path).writeAsBytes([1, 2, 3]);

      await controller.install();
      expect(controller.state, isA<UpdateFound>());
      expect(native.launched, isEmpty);
      expect(await File(path).exists(), isFalse);
    },
  );

  test('cancel midway returns to found', () async {
    // Slow the apk body down so cancel lands mid-download.
    http.handler = (request) async {
      final path = request.url.path;
      if (path.endsWith('/aurora-update.json')) {
        return jsonResponse(updateJson(version: '1.1.0'));
      }
      if (path.endsWith('.sha256')) {
        return streamResponse(200, utf8.encode('$apkHash  aurora-1.1.0.apk\n'));
      }
      return chunkedResponse([
        apkBytes.sublist(0, 3),
        apkBytes.sublist(3),
      ], delay: const Duration(milliseconds: 60));
    };
    await controller.checkForUpdates();

    final downloading = Completer<void>();
    controller.addListener(() {
      if (controller.state is UpdateDownloading &&
          (controller.state as UpdateDownloading).receivedBytes > 0 &&
          !downloading.isCompleted) {
        downloading.complete();
      }
    });
    final future = controller.download();
    await downloading.future.timeout(const Duration(seconds: 5));
    controller.cancelDownload();
    await future;
    expect(controller.state, isA<UpdateFound>());
    expect(
      await File('${dir.path}/updates/aurora-1.1.0.apk.part').exists(),
      isFalse,
    );
  });

  test('tampered checksum produces unsafe and deletes the file', () async {
    serveRelease(shaBody: '${'f' * 64}  aurora-1.1.0.apk\n');
    await controller.checkForUpdates();
    await controller.download();
    expect(controller.state, isA<UpdateUnsafe>());
    expect(
      (controller.state as UpdateUnsafe).reason,
      UnsafeReason.checksumMismatch,
    );
    expect(
      await File('${dir.path}/updates/aurora-1.1.0.apk').exists(),
      isFalse,
    );

    // "Download again" retries the same release.
    serveRelease();
    await controller.retry();
    expect(controller.state, isA<UpdateReadyToInstall>());
  });

  test('wrong signing certificate is unsafe', () async {
    native.archive = const ApkSignature(
      packageName: 'com.skltn.aurora',
      versionName: '1.1.0',
      versionCode: 2,
      signerSha256: 'different',
    );
    await controller.checkForUpdates();
    await controller.download();
    expect(
      (controller.state as UpdateUnsafe).reason,
      UnsafeReason.signerMismatch,
    );
  });

  test('lower version code is unsafe', () async {
    native.archive = const ApkSignature(
      packageName: 'com.skltn.aurora',
      versionName: '1.1.0',
      versionCode: 1,
      signerSha256: 'aa',
    );
    await controller.checkForUpdates();
    await controller.download();
    expect(
      (controller.state as UpdateUnsafe).reason,
      UnsafeReason.versionNotNewer,
    );
  });

  test('wifi-only blocks the download until wifi is back', () async {
    native.wifi = false;
    controller.dispose();
    controller = build(wifiOnly: () => true);
    controller.addListener(() => seen.add(controller.state));
    await controller.checkForUpdates();
    await controller.download();
    final found = controller.state as UpdateFound;
    expect(found.wifiOnlyBlocked, isTrue);
    expect(seen.whereType<UpdateDownloading>(), isEmpty);

    native.wifi = true;
    await controller.download();
    expect(controller.state, isA<UpdateReadyToInstall>());
  });

  test('checkDue respects the interval', () async {
    final t0 = DateTime.utc(2026, 12, 22, 12);
    await controller.checkForUpdates();
    expect(controller.checkDue(t0.add(const Duration(hours: 23))), isFalse);
    expect(controller.checkDue(t0.add(const Duration(hours: 25))), isTrue);
  });

  test('an initial lastCheckedAt survives a restart', () {
    controller.dispose();
    final earlier = DateTime.utc(2026, 12, 21, 12);
    controller = UpdateController(
      checker: UpdateChecker(client: http, userAgent: 'aurora-test'),
      downloader: ApkDownloader(
        client: http,
        directory: Directory('${dir.path}/updates'),
      ),
      native: native,
      currentVersion: '0.1.0',
      wifiOnly: () => false,
      clock: () => DateTime.utc(2026, 12, 22, 12),
      initialLastCheckedAt: earlier,
    );
    controller.addListener(() => seen.add(controller.state));
    expect(controller.lastCheckedAt, earlier);
    expect(controller.checkDue(DateTime.utc(2026, 12, 22, 11)), isFalse);
    expect(controller.checkDue(DateTime.utc(2026, 12, 22, 13)), isTrue);
  });

  test(
    'a successful check reports its time through the save callback',
    () async {
      final saved = <DateTime>[];
      controller.dispose();
      controller = UpdateController(
        checker: UpdateChecker(client: http, userAgent: 'aurora-test'),
        downloader: ApkDownloader(
          client: http,
          directory: Directory('${dir.path}/updates'),
        ),
        native: native,
        currentVersion: '0.1.0',
        wifiOnly: () => false,
        clock: () => DateTime.utc(2026, 12, 22, 12),
        onLastCheckedAt: saved.add,
      );
      controller.addListener(() => seen.add(controller.state));
      await controller.checkForUpdates();
      expect(saved, [DateTime.utc(2026, 12, 22, 12)]);
      expect(controller.lastCheckedAt, DateTime.utc(2026, 12, 22, 12));
    },
  );
}
