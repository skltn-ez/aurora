/// Reads the phone's ringer mode. Silence and vibrate stop Aurora from
/// reading answers aloud. A failure counts as not silent.
library;

import 'package:flutter/services.dart';

enum RingerMode { normal, silent, vibrate, unknown }

/// True when the phone must stay quiet.
bool isSilentRinger(RingerMode mode) =>
    mode == RingerMode.silent || mode == RingerMode.vibrate;

abstract interface class RingerModeReader {
  Future<RingerMode> read();
}

/// Android `AudioManager.ringerMode` through `RingerChannel.kt`.
final class MethodChannelRingerMode implements RingerModeReader {
  const MethodChannelRingerMode({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('com.skltn.aurora/ringer');

  final MethodChannel channel;

  @override
  Future<RingerMode> read() async {
    try {
      final String? raw = await channel.invokeMethod<String>('ringerMode');
      return switch (raw) {
        'normal' => RingerMode.normal,
        'silent' => RingerMode.silent,
        'vibrate' => RingerMode.vibrate,
        _ => RingerMode.unknown,
      };
    } catch (_) {
      return RingerMode.unknown;
    }
  }
}
