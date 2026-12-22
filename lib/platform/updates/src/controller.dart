/// One controller for the whole update flow: check GitHub, download the
/// APK, run the safety checks, hand off to Android's installer.
///
/// The screens (another package) watch [state]; this class never renders
/// anything and never touches the database.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'checker.dart';
import 'downloader.dart';
import 'native.dart';
import 'states.dart';
import 'verifier.dart';
import 'version.dart';

class UpdateController extends ChangeNotifier {
  UpdateController({
    required this.checker,
    required this.downloader,
    required this.native,
    required this.currentVersion,
    this.wifiOnly = _neverWifiOnly,
    DateTime Function()? clock,
    http.Client? ownedClient,
    DateTime? initialLastCheckedAt,
    FutureOr<void> Function(DateTime checkedAt)? onLastCheckedAt,
  }) : _state = UpdateIdle(currentVersion: currentVersion),
       _lastCheckedAt = initialLastCheckedAt {
    _clock = clock ?? DateTime.now;
    _ownedClient = ownedClient;
    _onLastCheckedAt = onLastCheckedAt;
  }

  /// Builds the production controller: real HTTP, the app's cache folder,
  /// the installed version from package_info_plus, and the MethodChannel
  /// native side.
  static Future<UpdateController> create({
    http.Client? client,
    Directory? downloadDir,
    bool Function()? wifiOnly,
    DateTime? initialLastCheckedAt,
    FutureOr<void> Function(DateTime checkedAt)? onLastCheckedAt,
  }) async {
    final owned = client ?? http.Client();
    final info = await PackageInfo.fromPlatform();
    final dir =
        downloadDir ??
        Directory('${(await getTemporaryDirectory()).path}/updates');
    return UpdateController(
      checker: UpdateChecker(client: owned),
      downloader: ApkDownloader(client: owned, directory: dir),
      native: MethodChannelUpdateNative(),
      currentVersion: info.version,
      wifiOnly: wifiOnly ?? _neverWifiOnly,
      ownedClient: owned,
      initialLastCheckedAt: initialLastCheckedAt,
      onLastCheckedAt: onLastCheckedAt,
    );
  }

  static bool _neverWifiOnly() => false;

  /// The collaborators, exposed read-only for tests and diagnostics.
  final UpdateChecker checker;
  final ApkDownloader downloader;
  final UpdateNative native;

  late final DateTime Function() _clock;
  http.Client? _ownedClient;

  /// The installed version name, e.g. `0.1.0`.
  final String currentVersion;

  /// Reads the "Wi-Fi only" setting. When it returns true, downloads only
  /// start on Wi-Fi.
  final bool Function() wifiOnly;

  UpdateState _state;
  UpdateInfo? _info;
  DownloadCancel? _cancel;
  bool _disposed = false;
  DateTime? _lastCheckedAt;
  FutureOr<void> Function(DateTime checkedAt)? _onLastCheckedAt;

  /// The current state. Listen to this controller for changes.
  UpdateState get state => _state;

  /// When the last successful check ran, for "Last checked …" and the
  /// once-a-day automatic check.
  DateTime? get lastCheckedAt => _lastCheckedAt;

  /// Whether an automatic check is due at [now]: never checked, or the last
  /// one is older than [interval] (once a day by default).
  bool checkDue(DateTime now, {Duration interval = const Duration(hours: 24)}) {
    final last = _lastCheckedAt;
    if (last == null) return true;
    return now.difference(last) >= interval;
  }

  bool get _busy => switch (_state) {
    UpdateChecking() || UpdateDownloading() || UpdateVerifying() => true,
    _ => false,
  };

  void _emit(UpdateState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  /// Asks GitHub for the latest release. Safe to call from idle, up-to-date
  /// and failed states; ignored while another step is running.
  Future<void> checkForUpdates() async {
    if (_busy) return;
    _emit(UpdateChecking(currentVersion: currentVersion));
    final Version? current = Version.tryParse(currentVersion);
    try {
      final outcome = await checker.check(
        currentVersion: current ?? Version.zero,
      );
      _lastCheckedAt = _clock();
      // Persist the check time so a restart does not forget it; a failing
      // save must not fail the check itself.
      try {
        await _onLastCheckedAt?.call(_lastCheckedAt!);
      } catch (_) {}
      switch (outcome) {
        case UpdateAvailable(:final info):
          _info = info;
          _emit(
            UpdateFound(
              info: info,
              currentVersion: currentVersion,
              lastCheckedAt: _lastCheckedAt,
            ),
          );
        case UpdateNone():
          _emit(
            UpdateUpToDate(
              currentVersion: currentVersion,
              lastCheckedAt: _lastCheckedAt,
            ),
          );
      }
    } on UpdateCheckException catch (e) {
      _emit(UpdateFailed(reason: e.failure, currentVersion: currentVersion));
    }
  }

  /// Starts the download from [UpdateFound]. With "Wi-Fi only" on and no
  /// Wi-Fi, stays in [UpdateFound] with [UpdateFound.wifiOnlyBlocked] set.
  Future<void> download() async {
    final info = _info;
    if (info == null || _busy) return;
    if (_state is! UpdateFound && _state is! UpdateUnsafe) return;

    if (wifiOnly() && !await native.isOnWifi()) {
      _emit(
        UpdateFound(
          info: info,
          currentVersion: currentVersion,
          lastCheckedAt: _lastCheckedAt,
          wifiOnlyBlocked: true,
        ),
      );
      return;
    }

    final cancel = DownloadCancel();
    _cancel = cancel;
    var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
    _emit(UpdateDownloading(info: info, receivedBytes: 0));
    try {
      final files = await downloader.download(
        info,
        cancel: cancel,
        onProgress: (received, total) {
          // Progress can fire per chunk; notify at most ~12 times a second,
          // and always once the announced total is reached.
          final done = total != null && received >= total;
          final now = _clock();
          if (!done && now.difference(lastEmit).inMilliseconds < 80) {
            return;
          }
          lastEmit = now;
          _emit(
            UpdateDownloading(
              info: info,
              receivedBytes: received,
              totalBytes: total,
            ),
          );
        },
      );
      _emit(UpdateVerifying(info: info));
      final unsafe = await ApkVerifier(native: native)
          .verify(apk: files.apk, sha256File: files.sha256);
      if (unsafe != null) {
        _emit(UpdateUnsafe(reason: unsafe, currentVersion: currentVersion));
        return;
      }
      _emit(UpdateReadyToInstall(info: info, filePath: files.apk.path));
    } on DownloadCancelled {
      _emit(
        UpdateFound(
          info: info,
          currentVersion: currentVersion,
          lastCheckedAt: _lastCheckedAt,
        ),
      );
    } on UpdateFailure catch (e) {
      _emit(UpdateFailed(reason: e, currentVersion: currentVersion));
    } on Exception catch (e) {
      _emit(
        UpdateFailed(
          reason: UpdateDownloadFailed('$e'),
          currentVersion: currentVersion,
        ),
      );
    } finally {
      _cancel = null;
    }
  }

  /// Cancels a running download; the flow returns to [UpdateFound].
  void cancelDownload() => _cancel?.cancel();

  /// Hands the verified APK to Android's installer.
  ///
  /// The file's SHA-256 is checked again right before the installer opens,
  /// and the state stays [UpdateReadyToInstall] afterwards: a user who
  /// cancels the system installer can try again without downloading the APK
  /// a second time. When "install unknown apps" is not allowed yet, moves
  /// to [UpdateNeedsPermission]; call [openInstallSettings] then [install]
  /// again once the user is back. If the downloaded file is gone (cache
  /// cleaned, hash no longer matching), falls back to [UpdateFound] so the
  /// download can run again.
  Future<void> install() async {
    final state = _state;
    final (info, path) = switch (state) {
      UpdateReadyToInstall(:final info, :final filePath) => (info, filePath),
      UpdateNeedsPermission(:final info, :final filePath) => (info, filePath),
      _ => (null, null),
    };
    if (info == null || path == null) return;
    UpdateFound found() => UpdateFound(
      info: info,
      currentVersion: currentVersion,
      lastCheckedAt: _lastCheckedAt,
    );
    try {
      if (!await native.canInstallUnknownApps()) {
        _emit(UpdateNeedsPermission(info: info, filePath: path));
        return;
      }
      final apk = File(path);
      if (!await apk.exists()) {
        _emit(found());
        return;
      }
      final stillValid = await ApkVerifier(native: native)
          .confirmHash(apk: apk, sha256File: File('$path.sha256'));
      if (!stillValid) {
        _emit(found());
        return;
      }
      await native.launchInstall(path);
      _emit(UpdateReadyToInstall(info: info, filePath: path));
    } on Exception catch (e) {
      _emit(
        UpdateFailed(
          reason: UpdateInstallFailed('$e'),
          currentVersion: currentVersion,
        ),
      );
    }
  }

  /// Opens Android's "allow from this source" screen. The caller should call
  /// [install] again when the user returns.
  Future<void> openInstallSettings() => native.openInstallSettings();

  /// The screen's "try again" / "download again" button. Failed checks go
  /// back to GitHub; failed or unsafe downloads retry the download of the
  /// last found release.
  Future<void> retry() async {
    switch (_state) {
      case UpdateFailed():
        await checkForUpdates();
      case UpdateUnsafe():
        await download();
      default:
        return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    _ownedClient?.close();
    super.dispose();
  }
}
