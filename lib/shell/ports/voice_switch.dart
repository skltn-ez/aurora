/// The one [Voice] the app provides. It reads the `voiceService` setting
/// each time Talk starts listening or speaking, so a change in Settings
/// applies at once without a restart. The setting is either a built-in
/// service name or the id of a saved own service (`own_...`).
library;

import 'dart:async';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/platform/voice/src/keyed_voice.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/own_voice_service.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:http/http.dart' as http;

/// Reads the raw `voiceService` setting; null when none is saved.
typedef VoiceSetting = Future<String?> Function();

/// Whether answers may be read with the chosen key service's voice.
typedef OwnVoiceSetting = Future<bool> Function();

Future<bool> _ownVoiceOff() async => false;

/// The voices for one call: [listen] hears, [speak] reads aloud. They are
/// the phone's voice for a half the service does not provide.
final class _Route {
  const _Route(this.listen, this.speak);

  final Voice listen;
  final Voice speak;
}

/// Sends each call to the phone's voice, a built-in keyed service, or a
/// saved own service. Never throws from [speak] or [stopSpeaking].
final class SwitchingVoice implements Voice {
  SwitchingVoice({
    required this.setting,
    required this.vault,
    this.ownVoiceSetting = _ownVoiceOff,
    OwnServiceStore? ownServices,
    Voice? phone,
    http.Client? client,
    this.native,
  }) : _ownServices = ownServices ?? vault.ownServices,
       _phone = phone ?? PhoneVoice(),
       _client = client ?? http.Client();

  final VoiceSetting setting;

  /// Off unless the person turned on `Use my <service> voice`. Listening
  /// always follows [setting]; only reading aloud is held back.
  final OwnVoiceSetting ownVoiceSetting;
  final KeyVault vault;
  final OwnServiceStore _ownServices;
  final Voice _phone;
  final http.Client _client;

  /// Native ports for the keyed voices; null builds the real ones lazily.
  final NativeVoicePorts? native;

  final Map<VoiceService, Voice> _keyed = <VoiceService, Voice>{};
  final Map<String, ({String signature, Voice voice})> _ownVoices =
      <String, ({String signature, Voice voice})>{};
  Voice? _lastListen;

  /// The voice for a built-in service. OpenAI voice reuses the saved AI key.
  /// ElevenLabs and Deepgram use their own voice keys.
  Voice _builtIn(VoiceService service) {
    if (service == VoiceService.phone) return _phone;
    return _keyed.putIfAbsent(
      service,
      () => KeyedVoice(
        readKey: _readKey,
        choice: service,
        transport: _client,
        phone: _phone,
        native: native,
      ),
    );
  }

  /// Keys for the built-in services. A missing key is reported as null.
  Future<String?> _readKey(VoiceService service) async => switch (service) {
    VoiceService.openai => vault.read(AiService.openai),
    VoiceService.eleven => vault.readVoice(VoiceKeyProvider.eleven),
    VoiceService.deepgram => vault.readVoice(VoiceKeyProvider.deepgram),
    VoiceService.phone || VoiceService.own => null,
  };

  /// The voice for a saved own service. Its address is read fresh at each
  /// call; the voice is rebuilt only when the address or a name changes. The
  /// key is read from storage each time it is needed, and is null (so the
  /// phone takes over) when the service has been removed.
  Voice _ownVoice(String id, OwnVoiceEndpoint endpoint) {
    final String signature = endpoint.signature;
    final ({String signature, Voice voice})? existing = _ownVoices[id];
    if (existing != null && existing.signature == signature) {
      return existing.voice;
    }
    final Voice voice = KeyedVoice(
      // A key belongs to its address. If the address was changed meanwhile,
      // this voice still has the old one and must not get the new key.
      readKey: (VoiceService _) async {
        final OwnService? own = await _ownServices.findById(id);
        return own != null && Uri.parse(own.url) == endpoint.base
            ? own.key
            : null;
      },
      choice: VoiceService.own,
      transport: _client,
      phone: _phone,
      service: OwnVoiceService(endpoint),
      serviceLabel: endpoint.name,
      native: native,
    );
    _ownVoices[id] = (signature: signature, voice: voice);
    return voice;
  }

  /// Works out this call's voices from the setting as it is now.
  Future<_Route> _route() async {
    final String? raw = await setting();
    if (!isOwnVoiceSetting(raw)) {
      final Voice voice = _builtIn(voiceServiceFromSetting(raw));
      return _Route(voice, voice);
    }
    final OwnService? own = await _ownServices.findById(raw!);
    if (own == null) {
      // The saved service was removed: the phone's voice takes over.
      return _Route(_phone, _phone);
    }
    final OwnVoiceEndpoint endpoint = OwnVoiceEndpoint(
      base: Uri.parse(own.url),
      name: own.name,
      hear: own.hear,
      say: own.say,
      sound: own.sound,
    );
    final Voice voice = _ownVoice(own.id, endpoint);
    return _Route(
      endpoint.hear == null ? _phone : voice,
      endpoint.say == null ? _phone : voice,
    );
  }

  /// Closes the HTTP client that the keyed voices use.
  void dispose() {
    _client.close();
    _keyed.clear();
    _ownVoices.clear();
  }

  @override
  Stream<VoiceEvent> listen() {
    return Stream<_Route>.fromFuture(_route()).asyncExpand((_Route route) {
      _lastListen = route.listen;
      return route.listen.listen();
    });
  }

  @override
  Future<void> finish() async =>
      (_lastListen ?? (await _route()).listen).finish();

  @override
  Future<void> speak(String text) async {
    try {
      final _Route route = await _route();
      final Voice voice = await ownVoiceSetting() ? route.speak : _phone;
      await voice.speak(text);
    } catch (_) {
      // Reading aloud is optional; a failure never reaches the chat.
    }
  }

  @override
  Future<void> stopSpeaking() async {
    try {
      final _Route route = await _route();
      if (await ownVoiceSetting()) await route.speak.stopSpeaking();
    } catch (_) {
      // Nothing to stop in the chosen service.
    }
    try {
      await _phone.stopSpeaking();
    } catch (_) {
      // The phone is not speaking.
    }
  }
}
