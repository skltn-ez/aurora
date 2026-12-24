/// The states of the update flow, mirroring the design's update card:
/// idle, checking, up to date, found, needs permission, downloading,
/// verifying, ready to install, failed and unsafe.
library;

import 'version.dart';

/// What the checker found on GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.versionName,
    required this.apkUrl,
    required this.sha256Url,
    required this.notes,
    this.sizeBytes,
  });

  /// The release version, compared as numbers.
  final Version version;

  /// The raw version string from the asset name (`1.2.0`), used for file
  /// names on disk.
  final String versionName;

  final String apkUrl;
  final String sha256Url;

  /// The release notes as plain text. Render them as text only — never as
  /// HTML and never as links.
  final String notes;

  /// The APK size GitHub reports, when known.
  final int? sizeBytes;

  /// Notes split into display lines: blank lines dropped, markdown bullet
  /// and heading markers stripped.
  List<String> get noteLines => [
    for (final line in notes.split('\n'))
      if (_cleanLine(line) case final cleaned? when cleaned.isNotEmpty) cleaned,
  ];

  static String? _cleanLine(String line) {
    var t = line.trim();
    while (t.startsWith('#') || t.startsWith('-') || t.startsWith('*')) {
      t = t.substring(1).trimLeft();
    }
    return t.isEmpty ? null : t;
  }
}

/// Why the safety check refused an APK. The file is deleted in every case;
/// the unsafe screen picks its words from this.
enum UnsafeReason {
  /// The SHA-256 did not match, or the checksum file was malformed.
  checksumMismatch,

  /// The `.apk.sha256` file was missing or unreadable.
  checksumUnavailable,

  /// The APK's package name is not this app's.
  packageMismatch,

  /// The APK's version code is not higher than the installed one.
  versionNotNewer,

  /// The APK's signing certificate differs from the installed app's.
  signerMismatch,

  /// Android could not read the APK at all.
  apkUnreadable,
}

/// Why a check or download failed. [UpdateFailed] carries one of these.
sealed class UpdateFailure implements Exception {
  const UpdateFailure();
}

/// No internet connection, DNS failure or timeout.
final class UpdateNoInternet extends UpdateFailure {
  const UpdateNoInternet();
}

/// GitHub answered that requests must wait (a rate limit or a short
/// throttle). [retryAt] is when it should be fine to try again, when known.
final class UpdateRateLimited extends UpdateFailure {
  const UpdateRateLimited({this.retryAt});

  final DateTime? retryAt;
}

/// GitHub answered with an unexpected status.
final class UpdateServerError extends UpdateFailure {
  const UpdateServerError(this.status);

  final int status;
}

/// The release JSON or a download could not be understood.
final class UpdateBadResponse extends UpdateFailure {
  const UpdateBadResponse(this.detail);

  final String detail;
}

/// The release has an APK but no matching `.apk.sha256`, so the download
/// could never pass the safety check.
final class UpdateMissingFiles extends UpdateFailure {
  const UpdateMissingFiles();
}

/// The download grew past the size limit.
final class UpdateTooLarge extends UpdateFailure {
  const UpdateTooLarge(this.maxBytes);

  final int maxBytes;
}

/// The download itself failed (connection lost, redirect off GitHub, ...).
final class UpdateDownloadFailed extends UpdateFailure {
  const UpdateDownloadFailed(this.detail);

  final String detail;
}

/// Android refused to open its installer.
final class UpdateInstallFailed extends UpdateFailure {
  const UpdateInstallFailed(this.detail);

  final String detail;
}

/// The update flow's state. Exactly one is current at a time.
sealed class UpdateState {
  const UpdateState();
}

/// Nothing is happening; shows the current version and last check time.
final class UpdateIdle extends UpdateState {
  const UpdateIdle({required this.currentVersion, this.lastCheckedAt});

  final String currentVersion;
  final DateTime? lastCheckedAt;
}

final class UpdateChecking extends UpdateState {
  const UpdateChecking({required this.currentVersion});

  final String currentVersion;
}

/// The installed version is the newest one (or GitHub has no release yet).
final class UpdateUpToDate extends UpdateState {
  const UpdateUpToDate({required this.currentVersion, this.lastCheckedAt});

  final String currentVersion;
  final DateTime? lastCheckedAt;
}

/// A newer release exists and can be downloaded.
final class UpdateFound extends UpdateState {
  const UpdateFound({
    required this.info,
    required this.currentVersion,
    this.lastCheckedAt,
    this.wifiOnlyBlocked = false,
  });

  final UpdateInfo info;
  final String currentVersion;
  final DateTime? lastCheckedAt;

  /// Set when a download was refused because "Wi-Fi only" is on and the
  /// phone is not on Wi-Fi. The state stays [UpdateFound].
  final bool wifiOnlyBlocked;
}

/// The APK is verified and on disk; Android still needs permission to
/// install apps from this source.
final class UpdateNeedsPermission extends UpdateState {
  const UpdateNeedsPermission({required this.info, required this.filePath});

  final UpdateInfo info;
  final String filePath;
}

final class UpdateDownloading extends UpdateState {
  const UpdateDownloading({
    required this.info,
    required this.receivedBytes,
    this.totalBytes,
  });

  final UpdateInfo info;
  final int receivedBytes;
  final int? totalBytes;

  /// 0..1 progress, or null when the total size is unknown.
  double? get progress => totalBytes == null || totalBytes == 0
      ? null
      : (receivedBytes / totalBytes!).clamp(0.0, 1.0);
}

/// The APK is downloaded and the safety checks are running.
final class UpdateVerifying extends UpdateState {
  const UpdateVerifying({required this.info});

  final UpdateInfo info;
}

/// Verified and ready; [filePath] is the APK inside the cache folder.
final class UpdateReadyToInstall extends UpdateState {
  const UpdateReadyToInstall({required this.info, required this.filePath});

  final UpdateInfo info;
  final String filePath;
}

/// A check or download failed; [reason] says why.
final class UpdateFailed extends UpdateState {
  const UpdateFailed({required this.reason, required this.currentVersion});

  final UpdateFailure reason;
  final String currentVersion;
}

/// The downloaded APK failed a safety check and was deleted.
final class UpdateUnsafe extends UpdateState {
  const UpdateUnsafe({required this.reason, required this.currentVersion});

  final UnsafeReason reason;
  final String currentVersion;
}
