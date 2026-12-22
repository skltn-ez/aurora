/// Real [OwnServicesPort] over secure storage and the OpenAI-compatible
/// tester. Screens get [OwnServiceView] values only, never a saved key.
library;

import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/src/voice_service.dart'
    show kVoiceServiceSetting;
import 'package:aurora/ui/settings/keys_pane.dart' show kPreferredAgentSetting;
import 'package:aurora/ui/settings/settings_services.dart';

/// Connects the own-service store/tester to Settings.
final class AuroraOwnServicesPort implements OwnServicesPort {
  AuroraOwnServicesPort({
    required this.store,
    required this.tester,
    required this.settings,
  });

  final OwnServiceStore store;
  final OwnServiceTester tester;
  final SettingsRepository settings;

  @override
  Future<List<OwnServiceView>> list() => store.list();

  @override
  Stream<List<OwnServiceView>> watch() => store.watch();

  @override
  Future<OwnConnectResult> connect({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    AiCancelToken? cancel,
  }) {
    return tester.connect(
      url: url,
      key: key,
      existingId: existingId,
      clearKey: clearKey,
      cancel: cancel,
    );
  }

  @override
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) {
    return tester.checkAnswers(
      url: url,
      key: key,
      existingId: existingId,
      clearKey: clearKey,
      model: model,
      cancel: cancel,
    );
  }

  @override
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) {
    return tester.checkPhotos(
      url: url,
      key: key,
      existingId: existingId,
      clearKey: clearKey,
      model: model,
      cancel: cancel,
    );
  }

  @override
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  }) {
    return tester.checkSpeaks(
      url: url,
      key: key,
      existingId: existingId,
      clearKey: clearKey,
      model: model,
      sound: sound,
      cancel: cancel,
    );
  }

  @override
  Future<OwnTestStatus> checkHears({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    Uint8List? audio,
    String fileExtension = 'wav',
    AiCancelToken? cancel,
  }) {
    return tester.checkHears(
      url: url,
      key: key,
      existingId: existingId,
      clearKey: clearKey,
      model: model,
      audio: audio,
      fileExtension: fileExtension,
      cancel: cancel,
    );
  }

  @override
  Future<OwnSaveResult> save({
    String? id,
    required String url,
    String? key,
    bool clearKey = false,
    String? name,
    List<OwnModel>? found,
    bool updateAi = false,
    String? ai,
    String? see,
    bool updateVoice = false,
    String? hear,
    String? say,
    String? sound,
  }) {
    return store.save(
      id: id,
      url: url,
      key: key,
      clearKey: clearKey,
      name: name,
      found: found,
      updateAi: updateAi,
      ai: ai,
      see: see,
      updateVoice: updateVoice,
      hear: hear,
      say: say,
      sound: sound,
    );
  }

  @override
  Future<OwnServiceRemoval?> remove(String id) async {
    final RemovedOwnService removed = await store.remove(id);
    if (!removed.removed) return null;

    final String? agent = await settings.getString(kPreferredAgentSetting);
    final String? voice = await settings.getString(kVoiceServiceSetting);
    final bool agentWasPointing = agent == id;
    final bool voiceWasPointing = voice == id;

    if (agentWasPointing) {
      await settings.setString(kPreferredAgentSetting, 'builtin');
    }
    if (voiceWasPointing) {
      await settings.setString(kVoiceServiceSetting, 'phone');
    }

    return _OwnServiceRemovalHandle(
      removed: removed,
      settings: settings,
      serviceId: id,
      agentWasPointing: agentWasPointing,
      voiceWasPointing: voiceWasPointing,
    );
  }
}

final class _OwnServiceRemovalHandle implements OwnServiceRemoval {
  _OwnServiceRemovalHandle({
    required this._removed,
    required this._settings,
    required this._serviceId,
    required this._agentWasPointing,
    required this._voiceWasPointing,
  });

  final RemovedOwnService _removed;
  final SettingsRepository _settings;
  final String _serviceId;
  final bool _agentWasPointing;
  final bool _voiceWasPointing;
  bool _used = false;

  @override
  bool get removed => _removed.removed;

  @override
  Future<bool> restore() async {
    if (_used) return false;
    _used = true;
    try {
      if (await _restore()) return true;
    } catch (_) {
      _used = false;
      rethrow;
    }
    _used = false;
    return false;
  }

  Future<bool> _restore() async {
    final bool restored = await _removed.restore();
    if (!restored) return false;

    if (_agentWasPointing) {
      final String? current = await _settings.getString(kPreferredAgentSetting);
      if (current == 'builtin') {
        await _settings.setString(kPreferredAgentSetting, _serviceId);
      }
    }
    if (_voiceWasPointing) {
      final String? current = await _settings.getString(kVoiceServiceSetting);
      if (current == 'phone') {
        await _settings.setString(kVoiceServiceSetting, _serviceId);
      }
    }
    return true;
  }

  @override
  String toString() => 'OwnServiceRemoval(removed: $removed)';
}
