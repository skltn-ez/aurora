/// Saves the user's own AI keys in secure storage. Keys never go to the
/// database, logs, exports or error text.
library;

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/providers.dart';
import 'package:aurora/agent/remote/src/transport.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The storage the vault needs. Tests use an in-memory copy.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The phone's secure storage (Keystore on Android).
final class FlutterSecretStore implements SecretStore {
  FlutterSecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Builds a provider for a service with its key.
AiProvider providerFor(AiService service, String key, AiTransport transport) =>
    switch (service) {
      AiService.claude => ClaudeProvider(apiKey: key, transport: transport),
      AiService.openai => OpenAiProvider(apiKey: key, transport: transport),
      AiService.gemini => GeminiProvider(apiKey: key, transport: transport),
    };

final class KeyVault {
  KeyVault({required this.store, required this.transport});

  final SecretStore store;
  final AiTransport transport;

  static const int _minLength = 16;
  static const int _maxLength = 300;

  static String storageKeyFor(AiService service) =>
      'aurora.ai.key.${service.name}';

  /// The saved key, for the remote agent only. Callers outside the agent
  /// should use [saved] and [last4] instead.
  Future<String?> read(AiService service) => store.read(storageKeyFor(service));

  /// Services that have a saved key.
  Future<Set<AiService>> saved() async {
    final Set<AiService> out = <AiService>{};
    for (final AiService service in AiService.values) {
      final String? key = await read(service);
      if (key != null && key.isNotEmpty) {
        out.add(service);
      }
    }
    return out;
  }

  /// The last four characters of the saved key, for display only.
  Future<String?> last4(AiService service) async {
    final String? key = await read(service);
    if (key == null || key.length < 8) {
      return null;
    }
    return key.substring(key.length - 4);
  }

  /// Saves a key after checking its shape. The key is never echoed.
  Future<void> save(AiService service, String rawKey) async {
    final String key = _normalise(rawKey);
    await store.write(storageKeyFor(service), key);
  }

  Future<void> delete(AiService service) =>
      store.delete(storageKeyFor(service));

  /// Tests a key with the service's cheapest free call. Throws [AiError].
  Future<void> test(AiService service, String rawKey, {AiCancelToken? cancel}) {
    final String key = _normalise(rawKey);
    return providerFor(service, key, transport).testKey(cancel: cancel);
  }

  /// Tests a key, and saves it only if the test passes.
  Future<void> testAndSave(
    AiService service,
    String rawKey, {
    AiCancelToken? cancel,
  }) async {
    await test(service, rawKey, cancel: cancel);
    await save(service, rawKey);
  }

  String _normalise(String rawKey) {
    final String key = rawKey.trim();
    if (key.length < _minLength ||
        key.length > _maxLength ||
        !RegExp(r'^[\x21-\x7E]+$').hasMatch(key)) {
      throw const AiError(AiErrorKind.invalidKey);
    }
    return key;
  }
}
