import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the voice picked in Settings is the one the app reads', () {
    expect(kVoiceProviderSetting, kVoiceServiceSetting);
  });
}
