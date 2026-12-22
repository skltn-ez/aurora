/// Saves the user's own AI keys in secure storage. Keys never go to the
/// database, logs, exports or error text.
library;

import 'dart:async';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/own_service_store.dart';
import 'package:aurora/agent/remote/src/providers.dart';
import 'package:aurora/agent/remote/src/transport.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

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
      AiService.own => throw ArgumentError.value(
        service,
        'service',
        'use OwnAiProvider for OpenAI-compatible services',
      ),
    };

final class KeyVault {
  KeyVault({
    required this.store,
    required this.transport,
    OwnServiceStore? ownServices,
  }) : ownServices = ownServices ?? OwnServiceStore(store);

  final SecretStore store;
  final AiTransport transport;
  final OwnServiceStore ownServices;

  static const int _minLength = 16;
  static const int _maxLength = 300;

  static const List<AiService> _keyedServices = <AiService>[
    AiService.claude,
    AiService.openai,
    AiService.gemini,
  ];

  static String storageKeyFor(AiService service) =>
      'aurora.ai.key.${service.name}';

  /// The saved key, for the remote agent only. Callers outside the agent
  /// should use [saved] and [last4] instead.
  Future<String?> read(AiService service) {
    if (service == AiService.own) return Future<String?>.value(null);
    return store.read(storageKeyFor(service));
  }

  /// Services that have a saved key.
  Future<Set<AiService>> saved() async {
    final Set<AiService> out = <AiService>{};
    for (final AiService service in _keyedServices) {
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

/// Voice services whose keys the app keeps. They are never AI agents: their
/// keys live under their own storage names and are never read by the agent.
enum VoiceKeyProvider {
  eleven,
  deepgram;

  /// The probe for this service: a read-only, free account call. Sent with
  /// the key in a header only.
  Uri get probeUri => switch (this) {
    eleven => Uri.https('api.elevenlabs.io', '/v1/user'),
    deepgram => Uri.https('api.deepgram.com', '/v1/projects'),
  };

  /// The header that carries the key for [probeUri].
  String headerFor(String key) => switch (this) {
    eleven => 'xi-api-key',
    deepgram => 'Authorization',
  };

  String valueFor(String key) => switch (this) {
    eleven => key,
    deepgram => 'Token $key',
  };

  static VoiceKeyProvider? byId(String id) => switch (id) {
    'eleven' => VoiceKeyProvider.eleven,
    'deepgram' => VoiceKeyProvider.deepgram,
    _ => null,
  };
}

/// Voice keys, kept in the same secure storage and checked the same way.
extension VoiceKeys on KeyVault {
  static String storageKeyFor(VoiceKeyProvider p) =>
      'aurora.voice.key.${p.name}';

  Future<String?> readVoice(VoiceKeyProvider p) => store.read(storageKeyFor(p));

  Future<String?> voiceLast4(VoiceKeyProvider p) async {
    final String? key = await readVoice(p);
    if (key == null || key.length < 8) return null;
    return key.substring(key.length - 4);
  }

  /// Tests a voice key with its probe. Throws [AiError]; never echoes the key.
  Future<void> testVoice(VoiceKeyProvider p, String rawKey) async {
    final String key = _normalise(rawKey);
    await _probe(p, key);
  }

  /// Saves a voice key only when its probe passes.
  Future<void> testAndSaveVoice(VoiceKeyProvider p, String rawKey) async {
    final String key = _normalise(rawKey);
    await _probe(p, key);
    await store.write(storageKeyFor(p), key);
  }

  Future<void> deleteVoice(VoiceKeyProvider p) =>
      store.delete(storageKeyFor(p));

  Future<void> _probe(VoiceKeyProvider p, String key) async {
    final http.Response response;
    try {
      response = await transport.client
          .get(
            p.probeUri,
            headers: <String, String>{p.headerFor(key): p.valueFor(key)},
          )
          .timeout(transport.timeout);
    } on TimeoutException {
      throw const AiError(AiErrorKind.timeout);
    } catch (_) {
      throw const AiError(AiErrorKind.offline);
    }
    final int status = response.statusCode;
    if (status == 200) return;
    if (status == 401 || status == 403) throw const AiError(AiErrorKind.badKey);
    if (status == 429) throw const AiError(AiErrorKind.rateLimited);
    if (status >= 500) throw const AiError(AiErrorKind.server);
    throw const AiError(AiErrorKind.badResponse);
  }
}
