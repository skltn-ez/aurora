import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

void main() {
  final current = Version.tryParse('0.1.0')!;

  UpdateChecker checkerWith(FakeHttpClient client) =>
      UpdateChecker(client: client, userAgent: 'aurora-test');

  group('UpdateChecker.check', () {
    test('finds a newer release with its apk and checksum', () async {
      final client = FakeHttpClient(
        (_) async => jsonResponse(releaseJson(version: '1.1.0')),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect(outcome, isA<UpdateAvailable>());
      final info = (outcome as UpdateAvailable).info;
      expect(info.version, Version.tryParse('1.1.0'));
      expect(info.apkUrl, contains('aurora-1.1.0.apk'));
      expect(info.sha256Url, endsWith('.apk.sha256'));
      expect(info.noteLines, ['Dark mode', 'Faster today']);
      expect(client.requests.single.url.host, 'api.github.com');
      expect(client.requests.single.headers['user-agent'], 'aurora-test');
    });

    test('404 means no release yet', () async {
      final client = FakeHttpClient((_) async => streamResponse(404, []));
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect(
        outcome,
        isA<UpdateNone>().having(
          (o) => o.reason,
          'reason',
          UpdateNoneReason.noRelease,
        ),
      );
    });

    test('same or older version is up to date', () async {
      for (final version in ['0.1.0', '0.0.9']) {
        final client = FakeHttpClient(
          (_) async => jsonResponse(releaseJson(version: version)),
        );
        final outcome = await checkerWith(client)
            .check(currentVersion: current);
        expect(
          (outcome as UpdateNone).reason,
          UpdateNoneReason.upToDate,
          reason: version,
        );
      }
    });

    test('1.10.0 beats 1.9.0 numerically', () async {
      final client = FakeHttpClient(
        (_) async => jsonResponse(releaseJson(version: '1.10.0')),
      );
      final outcome = await checkerWith(client)
          .check(currentVersion: Version.tryParse('1.9.0')!);
      expect(outcome, isA<UpdateAvailable>());
    });

    test('drafts and pre-releases are ignored', () async {
      for (final flag in [
        {'draft': true},
        {'prerelease': true},
      ]) {
        final client = FakeHttpClient(
          (_) async => jsonResponse(
            releaseJson(
              version: '9.9.9',
              draft: flag['draft'] == true,
              prerelease: flag['prerelease'] == true,
            ),
          ),
        );
        final outcome = await checkerWith(client)
            .check(currentVersion: current);
        expect((outcome as UpdateNone).reason, UpdateNoneReason.noRelease);
      }
    });

    test('a release without an apk asset is no update', () async {
      final client = FakeHttpClient(
        (_) async => jsonResponse({
          ...releaseJson(version: '1.1.0', withSha256: false),
          'assets': [
            {
              'name': 'aurora-notes.txt',
              'browser_download_url': 'https://github.com/x/y',
              'size': 1,
            },
          ],
        }),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateNone).reason, UpdateNoneReason.noApkAsset);
    });

    test('an apk without its .sha256 is a missing-files failure', () async {
      final client = FakeHttpClient(
        (_) async =>
            jsonResponse(releaseJson(version: '1.1.0', withSha256: false)),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateMissingFiles>(),
          ),
        ),
      );
    });

    test('rate limit answers as UpdateRateLimited', () async {
      final client = FakeHttpClient(
        (_) async =>
            streamResponse(403, [], headers: {'x-ratelimit-remaining': '0'}),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>(),
          ),
        ),
      );
    });

    test('429 is a rate limit too', () async {
      final client = FakeHttpClient((_) async => streamResponse(429, []));
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>(),
          ),
        ),
      );
    });

    test('other bad statuses are server errors', () async {
      final client = FakeHttpClient((_) async => streamResponse(500, []));
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateServerError>().having((f) => f.status, 'status', 500),
          ),
        ),
      );
    });

    test('no internet maps socket and client errors', () async {
      for (final error in [
        const SocketException('no route'),
        http.ClientException('connection refused'),
        TimeoutException('too slow'),
      ]) {
        final client = FakeHttpClient((_) async => throw error);
        await expectLater(
          checkerWith(client).check(currentVersion: current),
          throwsA(
            isA<UpdateCheckException>().having(
              (e) => e.failure,
              'failure',
              isA<UpdateNoInternet>(),
            ),
          ),
          reason: '$error',
        );
      }
    });

    test('non-JSON body is a bad response', () async {
      final client = FakeHttpClient(
        (_) async => streamResponse(200, utf8.encode('<html>nope</html>')),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateBadResponse>(),
          ),
        ),
      );
    });
  });
}
