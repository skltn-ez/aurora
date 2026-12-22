/// A user's own OpenAI-compatible service as a voice: the same two audio calls
/// as OpenAI, sent to the address the user saved. The key is optional, since
/// a home server may need none, and it is sent only when there is one.
library;

import 'dart:typed_data';

import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/keyed_services.dart';
import 'package:aurora/platform/voice/src/openai_audio.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:http/http.dart' as http;

/// Where a saved own service listens and speaks. Holds no key. A null [hear]
/// means the phone listens; a null [say] means the phone speaks.
final class OwnVoiceEndpoint {
  const OwnVoiceEndpoint({
    required this.base,
    required this.name,
    this.hear,
    this.say,
    this.sound,
  });

  /// The saved base address, already normalized.
  final Uri base;

  /// Shown in notices, such as "My server voice did not work".
  final String name;
  final String? hear;
  final String? say;
  final String? sound;

  /// Identifies this endpoint: a change in any part needs a new voice.
  String get signature =>
      '$base\x00$name\x00${hear ?? ''}\x00${say ?? ''}\x00${sound ?? ''}';

  @override
  String toString() => 'OwnVoiceEndpoint($name)';
}

/// Transcribes and speaks through one saved own service.
final class OwnVoiceService implements KeyedVoiceService {
  OwnVoiceService(this.endpoint);

  final OwnVoiceEndpoint endpoint;

  @override
  VoiceService get service => VoiceService.own;

  /// Only the saved host passes; the port and scheme are pinned too.
  bool _allowHost(String host) => host == endpoint.base.host;

  @override
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final String? model = endpoint.hear;
    if (model == null) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return openAiStyleTranscribe(
      client: client,
      uri: ownEndpointUri(endpoint.base, '/audio/transcriptions'),
      apiKey: apiKey,
      model: model,
      audio: audio,
      fileName: fileName,
      allowHost: _allowHost,
      pinnedOrigin: endpoint.base,
      timeout: timeout,
    );
  }

  @override
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final String? model = endpoint.say;
    if (model == null) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return openAiStyleSpeak(
      client: client,
      uri: ownEndpointUri(endpoint.base, '/audio/speech'),
      apiKey: apiKey,
      model: model,
      voice: endpoint.sound ?? 'alloy',
      text: text,
      allowHost: _allowHost,
      pinnedOrigin: endpoint.base,
      timeout: timeout,
    );
  }
}
