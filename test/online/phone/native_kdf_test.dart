import 'dart:convert';

import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/phone/native_kdf.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('com.skltn.aurora/online.test');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('passes every UTF-8 passphrase as bytes to the native KDF', () async {
    final List<int> expected = List<int>.generate(32, (int i) => i);
    Map<Object?, Object?>? seen;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(call.method, 'deriveKey');
      seen = call.arguments as Map<Object?, Object?>;
      return Uint8List.fromList(expected);
    });
    for (final String passphrase in <String>[
      'Grüße aus Köln',
      'passphrase with emoji 🔐🌙',
      'हिंदी में लंबा वाक्यांश',
    ]) {
      final List<int> bytes = utf8Encode(passphrase);
      final List<int> salt = List<int>.filled(16, 7);
      final List<int> key = await NativeKdf(channel: channel)
          .deriveKey(passphrase: bytes, salt: salt, rounds: 1000000);
      expect(key, expected);
      expect(seen!['passphrase'], bytes);
      expect(seen!['salt'], salt);
      expect(seen!['rounds'], 1000000);
    }
  });

  test('falls back to the Dart KDF when the channel is missing', () async {
    final List<int> passphrase = utf8Encode('Grüße 🔐 हिंदी');
    final List<int> salt = List<int>.filled(16, 3);
    final List<int> viaChannel = await const NativeKdf(
      channel: MethodChannel('com.skltn.aurora.online.missing'),
    ).deriveKey(passphrase: passphrase, salt: salt, rounds: 2000);
    final List<int> direct = await const Pbkdf2Kdf().deriveKey(
      passphrase: passphrase,
      salt: salt,
      rounds: 2000,
    );
    expect(viaChannel, direct);
  });

  test('uses the phone model and falls back to Phone', () async {
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(call.method, 'deviceName');
      return 'Pixel 9 Pro';
    });
    expect(await onlineDeviceName(channel: channel), 'Pixel 9 Pro');
    expect(
      await onlineDeviceName(
        channel: const MethodChannel('com.skltn.aurora.online.missing'),
      ),
      'Phone',
    );
  });
}

List<int> utf8Encode(String text) => utf8.encode(text);
