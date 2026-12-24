import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('declares the foreground service permissions it needs', () {
    expect(manifest, contains('android.permission.FOREGROUND_SERVICE'));
    expect(
      manifest,
      contains('android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE'),
    );
    expect(manifest, contains('android.permission.CHANGE_NETWORK_STATE'));
    expect(manifest, contains('android.permission.WAKE_LOCK'));
    expect(manifest, contains('android.permission.CHANGE_WIFI_STATE'));
  });

  test('registers the computer service as a private connected device', () {
    final RegExp service = RegExp(
      r'<service[^>]*android:name="\.ComputerLinkService"[^>]*/>',
      dotAll: true,
    );
    final Match? match = service.firstMatch(manifest);
    expect(match, isNotNull, reason: 'ComputerLinkService is registered');
    final String tag = match!.group(0)!;
    expect(tag, contains('android:exported="false"'));
    expect(tag, contains('android:foregroundServiceType="connectedDevice"'));
    expect(tag, contains('android:stopWithTask="true"'));
  });
}
