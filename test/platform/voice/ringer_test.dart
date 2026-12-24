import 'package:aurora/platform/voice/src/ringer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('com.skltn.aurora/ringer');
  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() async {
    messenger().setMockMethodCallHandler(channel, null);
  });

  for (final (String raw, RingerMode mode) in <(String, RingerMode)>[
    ('normal', RingerMode.normal),
    ('silent', RingerMode.silent),
    ('vibrate', RingerMode.vibrate),
    ('unknown', RingerMode.unknown),
  ]) {
    test('reads the phone ringer mode: $raw', () async {
      messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
        expect(call.method, 'ringerMode');
        return raw;
      });
      final RingerModeReader reader = const MethodChannelRingerMode();
      expect(await reader.read(), mode);
      expect(
        isSilentRinger(mode),
        mode == RingerMode.silent || mode == RingerMode.vibrate,
      );
    });
  }

  test('a failed ringer read counts as not silent', () async {
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'unavailable');
    });
    final RingerMode mode = await const MethodChannelRingerMode().read();
    expect(mode, RingerMode.unknown);
    expect(isSilentRinger(mode), isFalse);
  });
}
