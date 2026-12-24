/// Native PBKDF2 on Android, over `com.skltn.aurora/online`, with the Dart
/// implementation in an isolate as the fallback.
library;

import 'dart:isolate';

import 'package:flutter/services.dart';

import '../core/crypto.dart';

/// The channel the Android side registers. Also answers the phone's model
/// for the device list.
const MethodChannel kOnlineChannel = MethodChannel('com.skltn.aurora/online');

/// Uses Android's HMAC-SHA256 for PBKDF2. Every failure falls back to the
/// Dart implementation in a background isolate, so the answer is always the
/// same bytes and a missing channel never crashes.
final class NativeKdf implements Kdf {
  const NativeKdf({
    this.channel = kOnlineChannel,
    this.timeout = const Duration(seconds: 30),
  });

  final MethodChannel channel;
  final Duration timeout;

  @override
  Future<List<int>> deriveKey({
    required List<int> passphrase,
    required List<int> salt,
    required int rounds,
  }) async {
    try {
      final Object? raw = await channel
          .invokeMethod<Object?>('deriveKey', <String, Object?>{
            // Bytes, not lists of numbers: Kotlin reads a ByteArray.
            'passphrase': Uint8List.fromList(passphrase),
            'salt': Uint8List.fromList(salt),
            'rounds': rounds,
          })
          .timeout(timeout);
      final List<int>? key = _keyOf(raw);
      if (key != null) return key;
    } catch (_) {
      // No native channel, an older build, or a failed call: fall through.
    }
    return Isolate.run<List<int>>(
      () => const Pbkdf2Kdf().deriveKey(
        passphrase: passphrase,
        salt: salt,
        rounds: rounds,
      ),
    );
  }

  List<int>? _keyOf(Object? raw) {
    if (raw is Uint8List) {
      return raw.length == kOnlineKeyLength ? raw : null;
    }
    if (raw is List<int>) {
      return raw.length == kOnlineKeyLength ? raw : null;
    }
    if (raw is List) {
      if (raw.length != kOnlineKeyLength) return null;
      final List<int> out = <int>[];
      for (final Object? item in raw) {
        if (item is! int) return null;
        out.add(item);
      }
      return out;
    }
    return null;
  }
}

/// The phone's model as the device list shows it, or "Phone" when the
/// channel cannot answer.
Future<String> onlineDeviceName({MethodChannel? channel}) async {
  try {
    final String? name = await (channel ?? kOnlineChannel).invokeMethod<String>(
      'deviceName',
    );
    final String trimmed = name?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
  } catch (_) {
    // No native channel: use the plain fallback.
  }
  return 'Phone';
}
