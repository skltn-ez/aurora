import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

void main() {
  final current = Version.tryParse('0.1.0')!;
  final now = DateTime.utc(2026, 12, 22, 12);

  UpdateChecker checkerWith(FakeHttpClient client) =>
      UpdateChecker(client: client, userAgent: 'aurora-test', clock: () => now);

  bool isUpdateFile(http.Request r) =>
      r.url.path.endsWith('/aurora-update.json');
  bool isLatest(http.Request r) => r.url.path.endsWith('/releases/latest');

  FakeHttpClient serving({
    required http.StreamedResponse Function() updateFile,
    http.StreamedResponse Function()? latest,
  }) => FakeHttpClient((request) async {
    if (isUpdateFile(request)) return updateFile();
    if (isLatest(request)) {
      return (latest ?? () => releaseRedirect('1.1.0'))();
    }
    throw StateError('unexpected request: ${request.url}');
  });

  group('UpdateChecker from aurora-update.json', () {
    test('finds a newer release and builds the file addresses', () async {
      final client = serving(
        updateFile: () => jsonResponse(updateJson(version: '1.1.0')),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      final info = (outcome as UpdateAvailable).info;
      expect(info.version, Version.tryParse('1.1.0'));
      expect(info.versionName, '1.1.0');
      expect(
        info.apkUrl,
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk',
      );
      expect(
        info.sha256Url,
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk.sha256',
      );
      expect(info.sizeBytes, 1024);
      expect(info.noteLines, ['Dark mode', 'Faster today']);
      expect(client.requests, hasLength(1));
      expect(client.requests.single.url.host, 'github.com');
      expect(client.requests.single.headers['user-agent'], 'aurora-test');
    });

    test('a missing size is allowed', () async {
      final client = serving(
        updateFile: () =>
            jsonResponse(updateJson(version: '1.1.0', size: null)),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateAvailable).info.sizeBytes, isNull);
    });

    test('notes keep their dashes and accents without a charset', () async {
      final client = serving(
        updateFile: () => http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode(
                updateJson(version: '1.1.0', notes: 'Café’s – नमस्ते'),
              ),
            ),
          ),
          200,
          headers: {'content-type': 'application/octet-stream'},
        ),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateAvailable).info.notes, 'Café’s – नमस्ते');
    });

    test('a version with anything but numbers and dots is not used', () async {
      for (final version in ['1.1.0x', '1.1.0-a/../b', 'v1.1.0', '1.1.0 ']) {
        final client = serving(
          updateFile: () => jsonResponse(updateJson(version: version)),
          latest: () => releaseRedirect('0.1.0'),
        );
        final outcome = await checkerWith(client)
            .check(currentVersion: current);
        expect(outcome, isA<UpdateNone>(), reason: version);
        expect(client.requests, hasLength(2), reason: version);
      }
    });

    test('notes are cut at 4000 characters', () async {
      final long = 'x' * 5000;
      final client = serving(
        updateFile: () =>
            jsonResponse(updateJson(version: '1.1.0', notes: long)),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateAvailable).info.notes, 'x' * 4000);
    });

    test('file fields are never used as addresses', () async {
      final body = <String, dynamic>{
        ...updateJson(version: '1.1.0'),
        'apk_url': 'https://evil.example/aurora.apk',
        'sha256_url': 'https://evil.example/aurora.apk.sha256',
      };
      final client = serving(updateFile: () => jsonResponse(body));
      final outcome = await checkerWith(client).check(currentVersion: current);
      final info = (outcome as UpdateAvailable).info;
      expect(info.apkUrl, startsWith('https://github.com/'));
      expect(info.sha256Url, startsWith('https://github.com/'));
      expect(client.requests, hasLength(1));
    });

    test('same or older version is up to date', () async {
      for (final version in ['0.1.0', '0.0.9']) {
        final client = serving(
          updateFile: () => jsonResponse(updateJson(version: version)),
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
      final client = serving(
        updateFile: () => jsonResponse(updateJson(version: '1.10.0')),
      );
      final outcome = await checkerWith(client)
          .check(currentVersion: Version.tryParse('1.9.0')!);
      expect(outcome, isA<UpdateAvailable>());
    });
  });

  group('UpdateChecker fallback to the release redirect', () {
    test('a 404 update file uses the tag from Location', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => releaseRedirect('1.1.0'),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      final info = (outcome as UpdateAvailable).info;
      expect(info.versionName, '1.1.0');
      expect(info.notes, '');
      expect(info.sizeBytes, isNull);
      expect(
        info.apkUrl,
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk',
      );
      expect(
        info.sha256Url,
        'https://github.com/skltn-ez/aurora/releases/download/'
        'v1.1.0/aurora-1.1.0.apk.sha256',
      );
      expect(client.requests, hasLength(2));
      final latestRequest = client.requests.last;
      expect(latestRequest.followRedirects, isFalse);
    });

    test('unreadable update files fall back', () async {
      final badBodies = <String, Object?>{
        'invalid JSON': 'not json',
        'not an object': '[]',
        'schema 2': {...updateJson(), 'schema': 2},
        'schema missing': {...updateJson()}..remove('schema'),
        'version missing': {...updateJson()}..remove('version'),
        'version unreadable': {...updateJson(), 'version': 'soon'},
        'apk name not exact': {
          ...updateJson(),
          'apk': 'aurora-1.1.0-release.apk',
        },
        'sha name not exact': {...updateJson(), 'sha256': 'checksums.txt'},
        'size zero': {...updateJson(), 'size': 0},
        'size negative': {...updateJson(), 'size': -5},
        'size not whole': {...updateJson(), 'size': '1024'},
        'notes missing': {...updateJson()}..remove('notes'),
        'notes not text': {...updateJson(), 'notes': 12},
      };
      for (final entry in badBodies.entries) {
        final body = entry.value;
        final client = serving(
          updateFile: () => body is String
              ? streamResponse(200, utf8.encode(body))
              : jsonResponse(body as Map<String, dynamic>),
          latest: () => releaseRedirect('1.1.0'),
        );
        final outcome = await checkerWith(client)
            .check(currentVersion: current);
        expect(outcome, isA<UpdateAvailable>(), reason: entry.key);
        expect(client.requests, hasLength(2), reason: entry.key);
      }
    });

    test('an update file over 64 KB falls back', () async {
      final huge = List<int>.filled(64 * 1024 + 1, 0x20);
      final client = serving(
        updateFile: () => streamResponse(200, huge),
        latest: () => releaseRedirect('1.1.0'),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect(outcome, isA<UpdateAvailable>());
      expect(client.requests, hasLength(2));
    });

    test('Location at /releases means no release yet', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(
          302,
          [],
          headers: {'location': 'https://github.com/skltn-ez/aurora/releases'},
        ),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateNone).reason, UpdateNoneReason.noRelease);
    });

    test('404 on releases/latest means no release yet', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(404, []),
      );
      final outcome = await checkerWith(client).check(currentVersion: current);
      expect((outcome as UpdateNone).reason, UpdateNoneReason.noRelease);
    });

    test('a same or older tag is up to date', () async {
      for (final version in ['0.1.0', '0.0.9']) {
        final client = serving(
          updateFile: () => streamResponse(404, []),
          latest: () => releaseRedirect(version),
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

    test('an unexpected Location is a bad response', () async {
      final locations = <String>[
        'https://evil.example/skltn-ez/aurora/releases/tag/v1.1.0',
        'http://github.com/skltn-ez/aurora/releases/tag/v1.1.0',
        'https://github.com/other/repo/releases/tag/v1.1.0',
        'https://github.com/skltn-ez/aurora/releases/tag/',
        'https://github.com/skltn-ez/aurora/releases/tag/vsoon',
        'https://github.com/skltn-ez/aurora/releases/tag/v1.1.0?x=1',
        'https://github.com/skltn-ez/aurora/releases/tag/v1.1.0/extra',
      ];
      for (final location in locations) {
        final client = serving(
          updateFile: () => streamResponse(404, []),
          latest: () =>
              streamResponse(302, [], headers: {'location': location}),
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
          reason: location,
        );
      }
    });

    test('a redirect without Location is a bad response', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(302, []),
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

    test('a 500 on the redirect is a server error', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(500, []),
      );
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
  });

  group('UpdateChecker failures', () {
    test('a 429 on the update file is a rate limit straight away', () async {
      final client = serving(updateFile: () => streamResponse(429, []));
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>().having((f) => f.retryAt, 'retryAt', null),
          ),
        ),
      );
      expect(client.requests, hasLength(1));
    });

    test('retry-after seconds becomes retryAt', () async {
      final client = serving(
        updateFile: () =>
            streamResponse(429, [], headers: {'retry-after': '120'}),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>().having(
              (f) => f.retryAt,
              'retryAt',
              now.add(const Duration(seconds: 120)),
            ),
          ),
        ),
      );
    });

    test('retry-after HTTP date becomes retryAt', () async {
      final when = now.add(const Duration(minutes: 10));
      final client = serving(
        updateFile: () => streamResponse(
          429,
          [],
          headers: {'retry-after': HttpDate.format(when)},
        ),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>().having((f) => f.retryAt, 'retryAt', when),
          ),
        ),
      );
    });

    test('x-ratelimit-reset becomes retryAt', () async {
      final reset = now.add(const Duration(minutes: 30));
      final client = serving(
        updateFile: () => streamResponse(
          403,
          [],
          headers: {
            'x-ratelimit-reset': '${reset.millisecondsSinceEpoch ~/ 1000}',
          },
        ),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>().having((f) => f.retryAt, 'retryAt', reset),
          ),
        ),
      );
    });

    test('a 403 with x-ratelimit-remaining is a rate limit', () async {
      final client = serving(
        updateFile: () =>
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

    test('a 403 without rate-limit headers is a server error', () async {
      final client = serving(updateFile: () => streamResponse(403, []));
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateServerError>().having((f) => f.status, 'status', 403),
          ),
        ),
      );
    });

    test('past and far-future retry times are ignored', () async {
      final headers = <Map<String, String>>[
        {'retry-after': '-10'},
        {'retry-after': '0'},
        {'retry-after': '${25 * 3600}'},
        {
          'retry-after': HttpDate.format(
            now.subtract(const Duration(minutes: 1)),
          ),
        },
        {
          'x-ratelimit-reset':
              '${now.add(const Duration(hours: 25)).millisecondsSinceEpoch ~/ 1000}',
        },
      ];
      for (final h in headers) {
        final client = serving(
          updateFile: () => streamResponse(429, [], headers: h),
        );
        await expectLater(
          checkerWith(client).check(currentVersion: current),
          throwsA(
            isA<UpdateCheckException>().having(
              (e) => e.failure,
              'failure',
              isA<UpdateRateLimited>().having(
                (f) => f.retryAt,
                'retryAt',
                null,
              ),
            ),
          ),
          reason: '$h',
        );
      }
    });

    test('a 429 on the redirect is a rate limit', () async {
      final client = serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(429, [], headers: {'retry-after': '60'}),
      );
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateRateLimited>().having(
              (f) => f.retryAt,
              'retryAt',
              now.add(const Duration(seconds: 60)),
            ),
          ),
        ),
      );
    });

    test('other bad statuses are server errors', () async {
      final client = serving(updateFile: () => streamResponse(500, []));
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

    test('no internet maps socket, client and timeout errors', () async {
      final errors = <Object>[
        const SocketException('no route'),
        http.ClientException('connection refused'),
        TimeoutException('too slow'),
      ];
      for (final error in errors) {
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

    test('no internet on the fallback is mapped too', () async {
      final client = FakeHttpClient((request) async {
        if (isUpdateFile(request)) return streamResponse(404, []);
        throw const SocketException('no route');
      });
      await expectLater(
        checkerWith(client).check(currentVersion: current),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.failure,
            'failure',
            isA<UpdateNoInternet>(),
          ),
        ),
      );
    });
  });

  test('no request ever goes to api.github.com', () async {
    final scripts = <FakeHttpClient>[
      serving(updateFile: () => jsonResponse(updateJson(version: '1.1.0'))),
      serving(
        updateFile: () => streamResponse(404, []),
        latest: () => releaseRedirect('1.1.0'),
      ),
      serving(updateFile: () => streamResponse(429, [])),
      serving(
        updateFile: () => streamResponse(404, []),
        latest: () => streamResponse(404, []),
      ),
    ];
    for (final client in scripts) {
      try {
        await checkerWith(client).check(currentVersion: current);
      } on UpdateCheckException catch (_) {}
      expect(client.requests, isNotEmpty);
      for (final request in client.requests) {
        expect(request.url.host, isNot('api.github.com'));
        expect(request.url.toString(), isNot(contains('api.github.com')));
      }
    }
  });
}
