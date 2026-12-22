/// The native side of updates, behind a small interface so tests can fake
/// it. On Android this is a MethodChannel into `UpdatesChannel.kt`, which
/// uses PackageManager for the APK checks and FileProvider for the install
/// intent. Nothing here trusts the Dart side: the certificate and version
/// code comparisons happen on raw PackageManager data.
library;

import 'package:flutter/services.dart';

/// What PackageManager says about an APK or the installed app.
class ApkSignature {
  const ApkSignature({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.signerSha256,
  });

  final String packageName;
  final String versionName;

  /// `versionCode` / `longVersionCode`, whichever the platform reports.
  final int versionCode;

  /// SHA-256 of the first signing certificate, lowercase hex.
  final String signerSha256;
}

abstract interface class UpdateNative {
  /// Reads [apkPath] as a package archive. Null when unreadable.
  Future<ApkSignature?> inspectApk(String apkPath);

  /// This app's own package info. Null when unavailable.
  Future<ApkSignature?> installedApp();

  /// Whether Android currently lets this app install APKs
  /// (`canRequestPackageInstalls`).
  Future<bool> canInstallUnknownApps();

  /// Whether the active network is Wi-Fi (for "Wi-Fi only" downloads).
  Future<bool> isOnWifi();

  /// Opens the system "allow from this source" screen for this app.
  Future<void> openInstallSettings();

  /// Hands [apkPath] to Android's package installer. The app is expected to
  /// close afterwards; the system shows its own confirmation.
  Future<void> launchInstall(String apkPath);
}

/// [UpdateNative] over the `com.skltn.aurora/updates` MethodChannel.
class MethodChannelUpdateNative implements UpdateNative {
  MethodChannelUpdateNative({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('com.skltn.aurora/updates');

  final MethodChannel channel;

  static const String _inspectApk = 'inspectApk';
  static const String _installedApp = 'installedApp';
  static const String _canInstall = 'canInstallUnknownApps';
  static const String _isWifi = 'isOnWifi';
  static const String _openSettings = 'openInstallSettings';
  static const String _launchInstall = 'launchInstall';

  @override
  Future<ApkSignature?> inspectApk(String apkPath) async {
    final raw = await channel.invokeMapMethod<String, Object?>(
      _inspectApk,
      apkPath,
    );
    return raw == null ? null : _signature(raw);
  }

  @override
  Future<ApkSignature?> installedApp() async {
    final raw = await channel.invokeMapMethod<String, Object?>(_installedApp);
    return raw == null ? null : _signature(raw);
  }

  @override
  Future<bool> canInstallUnknownApps() async =>
      await channel.invokeMethod<bool>(_canInstall) ?? false;

  @override
  Future<bool> isOnWifi() async =>
      await channel.invokeMethod<bool>(_isWifi) ?? false;

  @override
  Future<void> openInstallSettings() =>
      channel.invokeMethod<void>(_openSettings);

  @override
  Future<void> launchInstall(String apkPath) =>
      channel.invokeMethod<void>(_launchInstall, apkPath);

  static ApkSignature _signature(Map<String, Object?> map) {
    final versionCode = map['versionCode'];
    return ApkSignature(
      packageName: map['packageName'] as String? ?? '',
      versionName: map['versionName'] as String? ?? '',
      versionCode: versionCode is int
          ? versionCode
          : int.tryParse('$versionCode') ?? 0,
      signerSha256: map['signerSha256'] as String? ?? '',
    );
  }
}
