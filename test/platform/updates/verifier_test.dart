import 'dart:io';

import 'package:aurora/platform/updates/updates.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  const apkBytes = [1, 2, 3, 4, 5];
  final goodHash = sha256.convert(apkBytes).toString();

  late Directory dir;
  late File apk;
  late File sha;
  late FakeNative native;
  late ApkVerifier verifier;

  setUp(() async {
    dir = await tempDir();
    apk = File('${dir.path}/aurora-1.1.0.apk')..writeAsBytesSync(apkBytes);
    sha = File('${dir.path}/aurora-1.1.0.apk.sha256')
      ..writeAsStringSync('$goodHash  aurora-1.1.0.apk\n');
    native = FakeNative();
    verifier = ApkVerifier(native: native);
  });

  tearDown(() => deleteDir(dir));

  test('a good apk passes every check', () async {
    expect(await verifier.verify(apk: apk, sha256File: sha), isNull);
    expect(await apk.exists(), isTrue);
  });

  test('a tampered apk fails the hash check and is deleted', () async {
    sha.writeAsStringSync('${'0' * 64}  aurora-1.1.0.apk\n');
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.checksumMismatch,
    );
    expect(await apk.exists(), isFalse);
    expect(await sha.exists(), isFalse);
  });

  test('a malformed checksum file is unavailable', () async {
    sha.writeAsStringSync('not a hash\n');
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.checksumUnavailable,
    );
    expect(await apk.exists(), isFalse);
  });

  test('a missing checksum file is unavailable', () async {
    await sha.delete();
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.checksumUnavailable,
    );
  });

  test('a different package name is refused', () async {
    native.archive = const ApkSignature(
      packageName: 'com.evil.app',
      versionName: '1.1.0',
      versionCode: 2,
      signerSha256: 'aa',
    );
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.packageMismatch,
    );
    expect(await apk.exists(), isFalse);
  });

  test('a lower or equal version code is refused', () async {
    for (final code in [1, 0]) {
      native.archive = ApkSignature(
        packageName: 'com.skltn.aurora',
        versionName: '1.1.0',
        versionCode: code,
        signerSha256: 'aa',
      );
      expect(
        await verifier.verify(apk: apk, sha256File: sha),
        UnsafeReason.versionNotNewer,
        reason: 'versionCode $code',
      );
      // Restore the file for the next round.
      if (!await apk.exists()) {
        apk.writeAsBytesSync(apkBytes);
        sha.writeAsStringSync('$goodHash  aurora-1.1.0.apk\n');
      }
    }
  });

  test('a different signing certificate is refused', () async {
    native.archive = const ApkSignature(
      packageName: 'com.skltn.aurora',
      versionName: '1.1.0',
      versionCode: 2,
      signerSha256: 'bb',
    );
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.signerMismatch,
    );
    expect(await apk.exists(), isFalse);
  });

  group('confirmHash', () {
    test('a matching file still verifies', () async {
      expect(await verifier.confirmHash(apk: apk, sha256File: sha), isTrue);
      expect(await apk.exists(), isTrue);
    });

    test('a changed file fails and is deleted', () async {
      apk.writeAsBytesSync([9, 9, 9]);
      expect(await verifier.confirmHash(apk: apk, sha256File: sha), isFalse);
      expect(await apk.exists(), isFalse);
      expect(await sha.exists(), isFalse);
    });

    test('a missing checksum fails', () async {
      await sha.delete();
      expect(await verifier.confirmHash(apk: apk, sha256File: sha), isFalse);
      expect(await apk.exists(), isFalse);
    });
  });

  test('an unreadable apk archive is refused', () async {
    native.archive = null;
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.apkUnreadable,
    );
    native.inspectError = StateError('boom');
    apk.writeAsBytesSync(apkBytes);
    sha.writeAsStringSync('$goodHash  aurora-1.1.0.apk\n');
    expect(
      await verifier.verify(apk: apk, sha256File: sha),
      UnsafeReason.apkUnreadable,
    );
  });
}
