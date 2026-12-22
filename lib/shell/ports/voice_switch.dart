/// The one [Voice] the app provides. It reads the `voiceService` setting
/// each time Talk starts listening, so a change in Settings applies at once
/// without a restart.
library;

import 'dart:async';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/platform/voice/src/keyed_voice.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:http/http.dart' as http;

/// Reads the chosen [VoiceService] from settings.
typedef VoiceChoice = Future<VoiceService> Function();

/// Sends each call to the phone's voice or to the keyed service picked in
/// Settings. Never throws from [speak] or [stopSpeaking].
final class SwitchingVoice implements Voice {
  SwitchingVoice({
    required this.choice,
    required this.vault,
    Voice? phone,
    http.Client? client,
  }) : _phone = phone ?? PhoneVoice(),
       _client = client ?? http.Client();

  final VoiceChoice choice;
  final KeyVault vault;
  final Voice _phone;
  final http.Client _client;

  final Map<VoiceService, Voice> _keyed = <VoiceService, Voice>{};
  Voice? _lastListen;

  Voice _voiceFor(VoiceService service) {
    if (service == VoiceService.phone) return _phone;
    return _keyed.putIfAbsent(
      service,
      () => KeyedVoice(
        readKey: _readKey,
        choice: service,
        transport: _client,
        phone: _phone,
      ),
    );
  }

  /// OpenAI voice reuses the saved AI key. ElevenLabs and Deepgram use their
  /// own voice keys. A missing key is reported as null.
  Future<String?> _readKey(VoiceService service) async => switch (service) {
    VoiceService.openai => vault.read(AiService.openai),
    VoiceService.eleven => vault.readVoice(VoiceKeyProvider.eleven),
    VoiceService.deepgram => vault.readVoice(VoiceKeyProvider.deepgram),
    VoiceService.phone => null,
  };

  /// Closes the HTTP client that the keyed voices use.
  void dispose() {
    _client.close();
    _keyed.clear();
  }

  Future<Voice> _current() async => _voiceFor(await choice());

  @override
  Stream<VoiceEvent> listen() {
    return Stream<Voice>.fromFuture(_current()).asyncExpand((Voice v) {
      _lastListen = v;
      return v.listen();
    });
  }

  @override
  Future<void> finish() async => (_lastListen ?? await _current()).finish();

  @override
  Future<void> speak(String text) async {
    try {
      await (await _current()).speak(text);
    } catch (_) {
      // Reading aloud is optional; a failure never reaches the chat.
    }
  }

  @override
  Future<void> stopSpeaking() async {
    try {
      await (await _current()).stopSpeaking();
    } catch (_) {
      // Nothing to stop.
    }
  }
}
