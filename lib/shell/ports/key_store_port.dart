/// The "Your own keys" port. AI and voice keys both go through [KeyVault]:
/// secure storage, checked against their service before they are kept. A
/// voice key is never an AI agent.
library;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/ui/settings/settings_services.dart';

/// [KeyStore] over the app's [KeyVault].
final class AuroraKeyStore implements KeyStore {
  AuroraKeyStore(this.vault);

  final KeyVault vault;

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  /// The AI service a provider id stands for, or null for other ids.
  static AiService? serviceFor(String providerId) => switch (providerId) {
    'claude' => AiService.claude,
    'openai' => AiService.openai,
    'gemini' => AiService.gemini,
    _ => null,
  };

  @override
  Future<Map<String, String>> savedKeys() async {
    final Map<String, String> out = <String, String>{};
    for (final KeyProviderInfo p in providers) {
      final String? last4 = await _last4(p.id);
      if (last4 != null) out[p.id] = last4;
    }
    return out;
  }

  Future<String?> _last4(String providerId) async {
    final AiService? service = serviceFor(providerId);
    if (service != null) return vault.last4(service);
    final VoiceKeyProvider? voice = VoiceKeyProvider.byId(providerId);
    if (voice != null) return vault.voiceLast4(voice);
    return null;
  }

  @override
  Future<KeySaveResult> save(String providerId, String key) async {
    final AiService? service = serviceFor(providerId);
    final VoiceKeyProvider? voice = VoiceKeyProvider.byId(providerId);
    if (service == null && voice == null) {
      return const KeyRejected("That service isn't supported.");
    }
    try {
      if (service != null) {
        await vault.testAndSave(service, key);
      } else {
        await vault.testAndSaveVoice(voice!, key);
      }
      final String? last4 = await _last4(providerId);
      if (last4 == null) {
        return const KeyRejected("The key wasn't kept. Try again.");
      }
      return KeySaved(last4);
    } on AiError catch (error) {
      return KeyRejected(_messageFor(error.kind));
    } catch (_) {
      return const KeyRejected(
        "The key couldn't be checked. Check the connection and try again.",
      );
    }
  }

  @override
  Future<void> remove(String providerId) async {
    final AiService? service = serviceFor(providerId);
    if (service != null) {
      await vault.delete(service);
      return;
    }
    final VoiceKeyProvider? voice = VoiceKeyProvider.byId(providerId);
    if (voice != null) await vault.deleteVoice(voice);
  }

  @override
  Future<bool> test(String providerId) async {
    final AiService? service = serviceFor(providerId);
    final VoiceKeyProvider? voice = VoiceKeyProvider.byId(providerId);
    if (service == null && voice == null) return false;
    try {
      if (service != null) {
        final String? key = await vault.read(service);
        if (key == null || key.isEmpty) return false;
        await vault.test(service, key);
      } else {
        final String? key = await vault.readVoice(voice!);
        if (key == null || key.isEmpty) return false;
        await vault.testVoice(voice, key);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _messageFor(AiErrorKind kind) => switch (kind) {
    AiErrorKind.invalidKey =>
      "That doesn't look like a key from this service. Check it and try again.",
    AiErrorKind.badKey =>
      'The service did not accept that key. Check it and try again.',
    AiErrorKind.accessBlocked =>
      'Google knows this key but is blocking its project. Open Google AI '
          'Studio and look for a notice there.',
    AiErrorKind.offline =>
      "Couldn't reach the service. Check the connection and try again.",
    _ => 'The service could not check that key right now. Try again later.',
  };
}
