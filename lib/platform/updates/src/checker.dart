/// Reads the latest GitHub release for Aurora: which version is out, the
/// notes, and where its APK and checksum live. No token — the repo's
/// releases are public.
///
/// It never calls the GitHub API. It first reads the small
/// `aurora-update.json` published beside each release, and when that is
/// missing or unreadable it reads the `releases/latest` redirect's tag.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'http_guard.dart';
import 'states.dart';
import 'version.dart';

/// What [UpdateChecker.check] found.
sealed class UpdateCheckOutcome {
  const UpdateCheckOutcome();
}

/// A newer release exists.
final class UpdateAvailable extends UpdateCheckOutcome {
  const UpdateAvailable(this.info);

  final UpdateInfo info;
}

/// Nothing to install: already newest, no release yet, or the release has
/// no APK for this app.
final class UpdateNone extends UpdateCheckOutcome {
  const UpdateNone(this.reason);

  final UpdateNoneReason reason;
}

enum UpdateNoneReason { upToDate, noRelease, noApkAsset }

/// The check itself failed; [failure] says why.
final class UpdateCheckException implements Exception {
  const UpdateCheckException(this.failure);

  final UpdateFailure failure;

  @override
  String toString() => 'UpdateCheckException($failure)';
}

class UpdateChecker {
  UpdateChecker({
    http.Client? client,
    this.repo = 'skltn-ez/aurora',
    this.userAgent = 'aurora',
    this.timeout = const Duration(seconds: 20),
    DateTime Function()? clock,
  }) : client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final http.Client client;
  final String repo;
  final String userAgent;
  final Duration timeout;
  final DateTime Function() _clock;

  /// The update file may not be larger than this.
  static const int maxUpdateFileBytes = 64 * 1024;

  /// Notes longer than this are cut before reaching the screen.
  static const int maxNotesLength = 4000;

  /// Only plain numbers and dots: the name becomes part of an address and of
  /// a file name on the phone.
  static final RegExp _plainVersion = RegExp(r'^\d+(\.\d+){1,3}$');

  /// Asks GitHub for the latest release and compares its version with
  /// [currentVersion] as numbers.
  ///
  /// Throws [UpdateCheckException] on network, rate-limit and malformed
  /// responses.
  Future<UpdateCheckOutcome> check({required Version currentVersion}) async {
    final updateUri = Uri.https(
      'github.com',
      '/$repo/releases/latest/download/aurora-update.json',
    );
    final http.Response response;
    try {
      response = await guardedGet(
        client,
        updateUri,
        allowHost: isGitHubHost,
        headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
        timeout: timeout,
        maxBytes: maxUpdateFileBytes,
      );
    } on SocketException catch (_) {
      throw const UpdateCheckException(UpdateNoInternet());
    } on TimeoutException {
      throw const UpdateCheckException(UpdateNoInternet());
    } on http.ClientException {
      throw const UpdateCheckException(UpdateNoInternet());
    } on ResponseTooLarge {
      // Not something we can read; fall back to the release redirect.
      return _checkReleaseRedirect(currentVersion);
    } on UpdateDownloadFailed catch (e) {
      throw UpdateCheckException(UpdateBadResponse(e.detail));
    }

    final status = response.statusCode;
    if (_isRateLimited(status, response.headers)) {
      throw UpdateCheckException(_rateLimited(response.headers));
    }
    if (status == 404) {
      return _checkReleaseRedirect(currentVersion);
    }
    if (status != 200) {
      throw UpdateCheckException(UpdateServerError(status));
    }

    // GitHub serves release files without a charset, which `body` would read
    // as Latin-1 and garble any dash or accent in the notes.
    final info = _parseUpdateFile(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (info == null) {
      return _checkReleaseRedirect(currentVersion);
    }
    return _decide(info, currentVersion);
  }

  UpdateCheckOutcome _decide(UpdateInfo info, Version currentVersion) {
    if (info.version <= currentVersion) {
      return const UpdateNone(UpdateNoneReason.upToDate);
    }
    return UpdateAvailable(info);
  }

  /// Reads `releases/latest` without following its redirect and builds the
  /// file names from the tag it points at.
  Future<UpdateCheckOutcome> _checkReleaseRedirect(
    Version currentVersion,
  ) async {
    final uri = Uri.https('github.com', '/$repo/releases/latest');
    final http.StreamedResponse response;
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['User-Agent'] = userAgent;
      response = await client.send(request).timeout(timeout);
    } on SocketException catch (_) {
      throw const UpdateCheckException(UpdateNoInternet());
    } on TimeoutException {
      throw const UpdateCheckException(UpdateNoInternet());
    } on http.ClientException {
      throw const UpdateCheckException(UpdateNoInternet());
    }

    // Only the headers matter; do not wait for the page itself.
    unawaited(response.stream.listen((_) {}, onError: (_) {}).cancel());
    final status = response.statusCode;
    if (_isRateLimited(status, response.headers)) {
      throw UpdateCheckException(_rateLimited(response.headers));
    }
    if (status == 404) {
      return const UpdateNone(UpdateNoneReason.noRelease);
    }
    if (status != 301 &&
        status != 302 &&
        status != 303 &&
        status != 307 &&
        status != 308) {
      if (status == 200) {
        throw const UpdateCheckException(
          UpdateBadResponse('release redirect answered 200'),
        );
      }
      throw UpdateCheckException(UpdateServerError(status));
    }

    final location = response.headers['location'];
    if (location == null) {
      throw const UpdateCheckException(
        UpdateBadResponse('redirect without a location'),
      );
    }
    final target = Uri.tryParse(location);
    if (target == null || !_isStrictGitHubUrl(target)) {
      throw UpdateCheckException(
        UpdateBadResponse('unexpected release redirect: $location'),
      );
    }
    final path = target.path;
    final releasesPath = '/$repo/releases';
    if (path == releasesPath || path == '$releasesPath/') {
      return const UpdateNone(UpdateNoneReason.noRelease);
    }
    final prefix = '$releasesPath/tag/v';
    if (!path.startsWith(prefix)) {
      throw UpdateCheckException(
        UpdateBadResponse('unexpected release redirect: $location'),
      );
    }
    final versionName = path.substring(prefix.length);
    if (!_plainVersion.hasMatch(versionName)) {
      throw UpdateCheckException(
        UpdateBadResponse('unexpected release redirect: $location'),
      );
    }
    final version = Version.tryParse(versionName);
    if (version == null) {
      throw UpdateCheckException(
        UpdateBadResponse('unreadable release version: $versionName'),
      );
    }
    final info = _infoFor(version, versionName, '', null);
    return _decide(info, currentVersion);
  }

  bool _isStrictGitHubUrl(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == 'github.com' &&
      uri.hasPort == false &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment;

  UpdateInfo _infoFor(
    Version version,
    String versionName,
    String notes,
    int? sizeBytes,
  ) {
    final base = '/$repo/releases/download/v$versionName';
    return UpdateInfo(
      version: version,
      versionName: versionName,
      apkUrl: Uri.https(
        'github.com',
        '$base/aurora-$versionName.apk',
      ).toString(),
      sha256Url: Uri.https(
        'github.com',
        '$base/aurora-$versionName.apk.sha256',
      ).toString(),
      notes: notes,
      sizeBytes: sizeBytes,
    );
  }

  /// Returns null when the update file is not exactly what we expect, so
  /// the caller falls back to the release redirect.
  UpdateInfo? _parseUpdateFile(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['schema'] != 1) return null;

    final versionName = decoded['version'];
    if (versionName is! String || !_plainVersion.hasMatch(versionName)) {
      return null;
    }
    final version = Version.tryParse(versionName);
    if (version == null) return null;

    if (decoded['apk'] != 'aurora-$versionName.apk') return null;
    if (decoded['sha256'] != 'aurora-$versionName.apk.sha256') return null;

    final rawSize = decoded['size'];
    int? size;
    if (rawSize != null) {
      if (rawSize is! int || rawSize <= 0) return null;
      size = rawSize;
    }

    final rawNotes = decoded['notes'];
    if (rawNotes is! String) return null;
    final notes = rawNotes.length > maxNotesLength
        ? rawNotes.substring(0, maxNotesLength)
        : rawNotes;

    return _infoFor(version, versionName, notes, size);
  }

  bool _isRateLimited(int status, Map<String, String> headers) {
    if (status == 429) return true;
    if (status != 403) return false;
    final keys = headers.keys.map((k) => k.toLowerCase());
    return keys.any((k) => k == 'retry-after' || k.startsWith('x-ratelimit'));
  }

  UpdateRateLimited _rateLimited(Map<String, String> headers) {
    final now = _clock().toUtc();
    DateTime? retryAt;

    final retryAfter = headers['retry-after'];
    if (retryAfter != null) {
      final seconds = int.tryParse(retryAfter.trim());
      if (seconds != null) {
        retryAt = now.add(Duration(seconds: seconds));
      } else {
        try {
          retryAt = HttpDate.parse(retryAfter.trim());
        } catch (_) {
          retryAt = null;
        }
      }
    }

    if (retryAt == null) {
      final reset = headers['x-ratelimit-reset'];
      final seconds = reset == null ? null : int.tryParse(reset.trim());
      if (seconds != null) {
        retryAt = DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        );
      }
    }

    if (retryAt != null &&
        (!retryAt.isAfter(now) ||
            retryAt.isAfter(now.add(const Duration(hours: 24))))) {
      retryAt = null;
    }
    return UpdateRateLimited(retryAt: retryAt);
  }
}
