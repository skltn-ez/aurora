import 'dart:async';
import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

void main() {
  const apkBytes = [1, 2, 3, 4, 5];
  const shaText = 'deadbeef';

  UpdateInfo info({
    String versionName = '1.1.0',
    String apkUrl =
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk',
    String shaUrl =
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk.sha256',
  }) => UpdateInfo(
    version: Version.tryParse(versionName)!,
    versionName: versionName,
    apkUrl: apkUrl,
    sha256Url: shaUrl,
    notes: '',
    sizeBytes: apkBytes.length,
  );

  ApkDownloader downloaderFor(
    FakeHttpClient client,
    Directory dir, {
    int maxBytes = 1 << 20,
  }) => ApkDownloader(client: client, directory: dir, maxBytes: maxBytes);

  /// A client that serves the sha256 text then the APK bytes.
  FakeHttpClient goodClient({Map<String, String>? apkHeaders}) {
    return FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(200, apkBytes, headers: apkHeaders);
    });
  }

  test(
    'downloads apk and checksum, clears old files, reports progress',
    () async {
      final dir = await tempDir();
      addTearDown(() => deleteDir(dir));
      await File('${dir.path}/aurora-0.9.0.apk').writeAsBytes([9]);

      final client = goodClient();
      final progress = <int>[];
      final files = await downloaderFor(client, dir).download(
        info(),
        onProgress: (received, total) => progress.add(received),
      );

      expect(await files.apk.readAsBytes(), apkBytes);
      expect(await files.sha256.readAsString(), shaText);
      expect(await File('${dir.path}/aurora-0.9.0.apk').exists(), isFalse);
      expect(progress, isNotEmpty);
      expect(progress.last, apkBytes.length);
    },
  );

  test('cancel midway deletes the partial file and throws', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final chunks = [
      [1, 2],
      [3, 4],
      [5],
    ];
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return chunkedResponse(chunks, delay: const Duration(milliseconds: 10));
    });
    final cancel = DownloadCancel();
    final downloader = downloaderFor(client, dir);
    final future = downloader.download(info(), cancel: cancel);
    // Cancel after the first progress callback.
    await Future<void>.delayed(const Duration(milliseconds: 30));
    cancel.cancel();
    await expectLater(future, throwsA(isA<DownloadCancelled>()));
    expect(await File('${dir.path}/aurora-1.1.0.apk').exists(), isFalse);
    expect(await File('${dir.path}/aurora-1.1.0.apk.part').exists(), isFalse);
  });

  test('a redirect to another host is refused', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(
        302,
        [],
        headers: {'location': 'https://evil.example.com/aurora.apk'},
      );
    });
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(
        isA<UpdateDownloadFailed>().having(
          (f) => f.detail,
          'detail',
          contains('evil.example.com'),
        ),
      ),
    );
  });

  test('a redirect to plain http is refused', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(
        302,
        [],
        headers: {'location': 'http://github.com/x.apk'},
      );
    });
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(isA<UpdateDownloadFailed>()),
    );
  });

  test('redirects inside github.com are followed', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.host == 'release-assets.githubusercontent.com') {
        return streamResponse(200, apkBytes);
      }
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(
        302,
        [],
        headers: {
          'location':
              'https://release-assets.githubusercontent.com/aurora-1.1.0.apk',
        },
      );
    });
    final files = await downloaderFor(client, dir).download(info());
    expect(await files.apk.readAsBytes(), apkBytes);
    expect(client.requests.length, greaterThanOrEqualTo(3));
  });

  test('size limit from content-length refuses early', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(
        200,
        apkBytes,
        headers: {'content-length': '999999'},
      );
    });
    await expectLater(
      downloaderFor(client, dir, maxBytes: 10).download(info()),
      throwsA(isA<UpdateTooLarge>()),
    );
  });

  test('a truncated body fails and deletes the partial', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      // Announces 5 bytes but the stream ends after 3.
      return http.StreamedResponse(
        Stream.value([1, 2, 3]),
        200,
        headers: {'content-length': '5'},
        contentLength: 5,
      );
    });
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(isA<UpdateDownloadFailed>()),
    );
    expect(await File('${dir.path}/aurora-1.1.0.apk.part').exists(), isFalse);
  });

  test('non-200 apk status is a download failure', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      return streamResponse(404, []);
    });
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(isA<UpdateDownloadFailed>()),
    );
  });

  test('a missing checksum file is UpdateMissingFiles', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    final client = FakeHttpClient((_) async => streamResponse(404, []));
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(isA<UpdateMissingFiles>()),
    );
  });

  test('a refused response is closed, not read to the end', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    var bodyCancelled = false;
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      final controller = StreamController<List<int>>();
      controller.onCancel = () => bodyCancelled = true;
      return http.StreamedResponse(controller.stream, 500);
    });
    await expectLater(
      downloaderFor(client, dir).download(info()),
      throwsA(isA<UpdateDownloadFailed>()),
    );
    expect(bodyCancelled, isTrue);
  });

  test('an oversized response is closed, not read to the end', () async {
    final dir = await tempDir();
    addTearDown(() => deleteDir(dir));
    var bodyCancelled = false;
    final client = FakeHttpClient((request) async {
      if (request.url.path.endsWith('.sha256')) {
        return streamResponse(200, shaText.codeUnits);
      }
      final controller = StreamController<List<int>>();
      controller.onCancel = () => bodyCancelled = true;
      return http.StreamedResponse(
        controller.stream,
        200,
        headers: {'content-length': '999999'},
        contentLength: 999999,
      );
    });
    await expectLater(
      downloaderFor(client, dir, maxBytes: 10).download(info()),
      throwsA(isA<UpdateTooLarge>()),
    );
    expect(bodyCancelled, isTrue);
  });
}
