/// The safety gate between a downloaded file and Android's installer.
///
/// Every check is required. Any failure deletes the APK (and its checksum)
/// and returns an [UnsafeReason] the unsafe screen can show. Order follows
/// the plan: SHA-256 first, then package name, version code and signing
/// certificate — the last three through [UpdateNative] (PackageManager).
library;

import 'dart:io';

import 'package:crypto/crypto.dart';

import 'native.dart';
import 'states.dart';

class ApkVerifier {
  const ApkVerifier({required this.native});

  final UpdateNative native;

  /// Checks [apk] against [sha256File] and the installed app.
  ///
  /// Returns null when every check passes; otherwise the typed reason, with
  /// the downloaded files already deleted.
  Future<UnsafeReason?> verify({
    required File apk,
    required File sha256File,
  }) async {
    Future<UnsafeReason> refuse(UnsafeReason reason) async {
      await _deleteQuietly(apk);
      await _deleteQuietly(sha256File);
      return reason;
    }

    // 1. SHA-256 of the APK must match the `.apk.sha256` file.
    final expectedHash = await _readExpectedHash(sha256File);
    if (expectedHash == null) {
      return refuse(UnsafeReason.checksumUnavailable);
    }
    final String actualHash;
    try {
      actualHash = await _sha256Of(apk);
    } on FileSystemException {
      return refuse(UnsafeReason.apkUnreadable);
    }
    if (actualHash != expectedHash) {
      return refuse(UnsafeReason.checksumMismatch);
    }

    // 2-4. PackageManager checks against the installed app.
    final ApkSignature? installed;
    final ApkSignature? candidate;
    try {
      installed = await native.installedApp();
      candidate = await native.inspectApk(apk.path);
    } on Object {
      return refuse(UnsafeReason.apkUnreadable);
    }
    if (installed == null || candidate == null) {
      return refuse(UnsafeReason.apkUnreadable);
    }
    if (candidate.packageName != installed.packageName) {
      return refuse(UnsafeReason.packageMismatch);
    }
    if (candidate.versionCode <= installed.versionCode) {
      return refuse(UnsafeReason.versionNotNewer);
    }
    if (candidate.signerSha256.toLowerCase() !=
        installed.signerSha256.toLowerCase()) {
      return refuse(UnsafeReason.signerMismatch);
    }
    return null;
  }

  /// Re-checks only the SHA-256, right before the file is handed to the
  /// installer: the APK may have been replaced or cleaned up since [verify]
  /// ran. Returns false — and deletes both files — when the checksum is
  /// missing, unreadable or no longer matches.
  Future<bool> confirmHash({
    required File apk,
    required File sha256File,
  }) async {
    Future<bool> refuse() async {
      await _deleteQuietly(apk);
      await _deleteQuietly(sha256File);
      return false;
    }

    final expectedHash = await _readExpectedHash(sha256File);
    if (expectedHash == null) return refuse();
    final String actualHash;
    try {
      actualHash = await _sha256Of(apk);
    } on FileSystemException {
      return refuse();
    }
    if (actualHash != expectedHash) return refuse();
    return true;
  }

  /// The 64 hex chars a `.apk.sha256` file should start with, or null when
  /// the file is missing or does not look like a checksum.
  Future<String?> _readExpectedHash(File file) async {
    if (!await file.exists()) return null;
    final String text;
    try {
      text = await file.readAsString();
    } on FileSystemException {
      return null;
    }
    final match = RegExp(r'[0-9a-fA-F]{64}').firstMatch(text);
    return match?.group(0)?.toLowerCase();
  }

  Future<String> _sha256Of(File file) async {
    final collector = _DigestCollector();
    final conversion = sha256.startChunkedConversion(collector);
    await for (final chunk in file.openRead()) {
      conversion.add(chunk);
    }
    conversion.close();
    final digest = collector.digest;
    if (digest == null) {
      throw const FileSystemException('empty digest');
    }
    return digest.toString();
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Nothing useful to do; the install never happens anyway.
    }
  }
}

class _DigestCollector implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}
