/// Reads the latest GitHub release for Aurora: which APK to get, where the
/// checksum is, and the release notes. No token — the repo's releases are
/// public.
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
  }) : client = client ?? http.Client();

  final http.Client client;
  final String repo;
  final String userAgent;
  final Duration timeout;

  static final RegExp _apkName = RegExp(r'^aurora-(.+)\.apk$');
  static final RegExp _shaName = RegExp(r'^aurora-(.+)\.apk\.sha256$');

  /// Asks GitHub for the latest release and compares its version with
  /// [currentVersion] as numbers.
  ///
  /// Throws [UpdateCheckException] on network, rate-limit and malformed
  /// responses, and when the release has an APK but no matching checksum
  /// file ([UpdateMissingFiles]).
  Future<UpdateCheckOutcome> check({required Version currentVersion}) async {
    final uri = Uri.https('api.github.com', '/repos/$repo/releases/latest');
    final http.Response response;
    try {
      response = await guardedGet(
        client,
        uri,
        allowHost: isGitHubHost,
        headers: {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': userAgent,
        },
        timeout: timeout,
      );
    } on SocketException catch (_) {
      throw const UpdateCheckException(UpdateNoInternet());
    } on TimeoutException {
      throw const UpdateCheckException(UpdateNoInternet());
    } on http.ClientException {
      throw const UpdateCheckException(UpdateNoInternet());
    } on UpdateDownloadFailed catch (e) {
      throw UpdateCheckException(UpdateBadResponse(e.detail));
    }

    final status = response.statusCode;
    if (status == 404) {
      return const UpdateNone(UpdateNoneReason.noRelease);
    }
    if (status == 429 ||
        (status == 403 && response.headers['x-ratelimit-remaining'] == '0')) {
      throw const UpdateCheckException(UpdateRateLimited());
    }
    if (status != 200) {
      throw UpdateCheckException(UpdateServerError(status));
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const UpdateCheckException(
        UpdateBadResponse('release is not JSON'),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateCheckException(
        UpdateBadResponse('release is not an object'),
      );
    }

    // Drafts and pre-releases never come from releases/latest, but skip
    // them anyway if GitHub ever changes that.
    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      return const UpdateNone(UpdateNoneReason.noRelease);
    }

    final info = _parseRelease(decoded);
    if (info == null) {
      return const UpdateNone(UpdateNoneReason.noApkAsset);
    }
    if (info.version <= currentVersion) {
      return const UpdateNone(UpdateNoneReason.upToDate);
    }
    return UpdateAvailable(info);
  }

  UpdateInfo? _parseRelease(Map<String, dynamic> release) {
    final rawAssets = release['assets'];
    if (rawAssets is! List) return null;

    final apks = <String, _Asset>{};
    final checksums = <String, _Asset>{};
    for (final raw in rawAssets) {
      if (raw is! Map<String, dynamic>) continue;
      final name = raw['name'];
      final url = raw['browser_download_url'];
      if (name is! String || url is! String) continue;
      final apkMatch = _apkName.firstMatch(name);
      if (apkMatch != null) {
        apks[apkMatch.group(1)!] = _Asset(url, raw['size']);
        continue;
      }
      final shaMatch = _shaName.firstMatch(name);
      if (shaMatch != null) {
        checksums[shaMatch.group(1)!] = _Asset(url, raw['size']);
      }
    }

    // Pair each APK with its checksum by version name and keep the newest.
    UpdateInfo? best;
    for (final entry in apks.entries) {
      final versionName = entry.key;
      final version = Version.tryParse(versionName);
      if (version == null) continue;
      final checksum = checksums[versionName];
      if (checksum == null) {
        // An APK without its checksum can never pass the safety check.
        throw const UpdateCheckException(UpdateMissingFiles());
      }
      final info = UpdateInfo(
        version: version,
        versionName: versionName,
        apkUrl: entry.value.url,
        sha256Url: checksum.url,
        notes: release['body'] is String ? release['body'] as String : '',
        sizeBytes: entry.value.sizeBytes,
      );
      if (best == null || info.version > best.version) best = info;
    }
    return best;
  }
}

class _Asset {
  const _Asset(this.url, this.size);

  final String url;
  final Object? size;

  int? get sizeBytes => size is int ? size as int : int.tryParse('$size');
}
