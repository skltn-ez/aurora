/// The keyed voice services: OpenAI, ElevenLabs and Deepgram, each doing
/// both directions — recorded audio to words, and text to audio.
///
/// Endpoints and models (checked against the official docs on 2026-12-22):
/// - OpenAI:    POST https://api.openai.com/v1/audio/transcriptions
///             model `gpt-transcribe`; POST /v1/audio/speech model
///             `gpt-4o-mini-tts` voice `alloy`.
/// - ElevenLabs: POST https://api.elevenlabs.io/v1/speech-to-text
///             model_id `scribe_v3`; POST /v1/text-to-speech/{voice_id}
///             model_id `eleven_v4_turbo`, voice picked from GET /v1/voices.
/// - Deepgram:  POST https://api.deepgram.com/v1/listen?model=nova-3
///             &language=multi&smart_format=true; POST /v1/speak
///             model `aura-2-thalia-en` (linear16/wav).
///
/// Keys go only into auth headers. Every failure throws [VoiceCallError],
/// which cannot contain the key.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'http.dart';
import 'voice_service.dart';

/// Longest text sent to a speech service. The interface caps answers at
/// 1,000 characters; this is a second guard.
const int kVoiceSpeakMaxChars = 1000;

/// One keyed service: transcribe recorded audio and synthesize speech.
abstract interface class KeyedVoiceService {
  VoiceService get service;

  /// Uploads [audio] and returns the words. [fileName] only names the part.
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout,
  });

  /// Returns the audio bytes for [text] (already capped by the caller).
  /// [fileExtension] names the format for the temp file.
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout,
  });
}

KeyedVoiceService keyedServiceFor(VoiceService service) => switch (service) {
  VoiceService.openai => OpenAiVoiceService(),
  VoiceService.eleven => ElevenLabsVoiceService(),
  VoiceService.deepgram => DeepgramVoiceService(),
  VoiceService.phone => throw ArgumentError.value(
    service,
    'service',
    'the phone voice needs no key',
  ),
};

bool _isHost(String host, String domain) =>
    host == domain || host.endsWith('.$domain');

/// Reads a JSON object body; null when it is not one.
Map<String, Object?>? _jsonObject(Uint8List body) {
  try {
    final Object? decoded = jsonDecode(utf8.decode(body));
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Throws [VoiceCallError] for a non-2xx status.
void _expectOk(VoiceCallResponse response) {
  if (response.status >= 200 && response.status < 300) return;
  throw VoiceCallError(voiceErrorForStatus(response.status));
}

/// OpenAI audio API: `gpt-transcribe` for hearing, `gpt-4o-mini-tts` for
/// speaking. Docs: https://developers.openai.com/api/docs/guides/speech-to-text
/// and https://developers.openai.com/api/docs/guides/text-to-speech
final class OpenAiVoiceService implements KeyedVoiceService {
  @override
  VoiceService get service => VoiceService.openai;

  static bool _host(String host) => _isHost(host, 'openai.com');

  @override
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('https://api.openai.com/v1/audio/transcriptions'),
          )
          ..headers['Authorization'] = 'Bearer $apiKey'
          ..fields['model'] = 'gpt-transcribe'
          ..fields['response_format'] = 'json'
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              audio,
              filename: fileName,
              contentType: http.MediaType('audio', 'wav'),
            ),
          );
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    final json = _jsonObject(response.body);
    final text = json?['text'];
    if (text is! String) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return text;
  }

  @override
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final request =
        http.Request(
            'POST',
            Uri.parse('https://api.openai.com/v1/audio/speech'),
          )
          ..headers['Authorization'] = 'Bearer $apiKey'
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(<String, Object?>{
            'model': 'gpt-4o-mini-tts',
            'input': text,
            'voice': 'alloy',
            'response_format': 'mp3',
          });
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    if (response.body.isEmpty) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return (bytes: response.body, fileExtension: 'mp3');
  }
}

/// ElevenLabs Scribe for hearing and Eleven v4 Turbo for speaking.
/// Docs: https://elevenlabs.io/docs/api-reference/speech-to-text/convert
/// and https://elevenlabs.io/docs/api-reference/text-to-speech/convert
final class ElevenLabsVoiceService implements KeyedVoiceService {
  ElevenLabsVoiceService();

  @override
  VoiceService get service => VoiceService.eleven;

  static bool _host(String host) => _isHost(host, 'elevenlabs.io');

  /// The account's first voice, fetched once and kept for the session.
  String? _voiceId;

  @override
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('https://api.elevenlabs.io/v1/speech-to-text'),
          )
          ..headers['xi-api-key'] = apiKey
          ..fields['model_id'] = 'scribe_v3'
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              audio,
              filename: fileName,
              contentType: http.MediaType('audio', 'wav'),
            ),
          );
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    final json = _jsonObject(response.body);
    final text = json?['text'];
    if (text is! String) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return text;
  }

  @override
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final voiceId = await _firstVoiceId(client, apiKey, timeout);
    final request =
        http.Request(
            'POST',
            Uri.parse(
              'https://api.elevenlabs.io/v1/text-to-speech/$voiceId'
              '?output_format=mp3_44100_128',
            ),
          )
          ..headers['xi-api-key'] = apiKey
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(<String, Object?>{
            'text': text,
            'model_id': 'eleven_v4_turbo',
          });
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    if (response.body.isEmpty) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return (bytes: response.body, fileExtension: 'mp3');
  }

  /// GET /v1/voices and keep the first voice id. A key with no voices cannot
  /// speak; that is a service failure, not a bad key.
  Future<String> _firstVoiceId(
    http.Client client,
    String apiKey,
    Duration timeout,
  ) async {
    final cached = _voiceId;
    if (cached != null) return cached;
    final request = http.Request(
      'GET',
      Uri.parse('https://api.elevenlabs.io/v1/voices'),
    )..headers['xi-api-key'] = apiKey;
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    final json = _jsonObject(response.body);
    final voices = json?['voices'];
    if (voices is List) {
      for (final voice in voices) {
        if (voice is Map && voice['voice_id'] is String) {
          return _voiceId = voice['voice_id'] as String;
        }
      }
    }
    throw const VoiceCallError(VoiceCallErrorKind.failed);
  }
}

/// Deepgram Nova-3 for hearing and Aura-2 for speaking.
/// Docs: https://developers.deepgram.com/docs/pre-recorded-audio
/// and https://developers.deepgram.com/docs/text-to-speech
final class DeepgramVoiceService implements KeyedVoiceService {
  @override
  VoiceService get service => VoiceService.deepgram;

  static bool _host(String host) => _isHost(host, 'deepgram.com');

  @override
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final request =
        http.Request(
            'POST',
            Uri.parse(
              'https://api.deepgram.com/v1/listen'
              '?model=nova-3&language=multi&smart_format=true',
            ),
          )
          ..headers['Authorization'] = 'Token $apiKey'
          ..headers['Content-Type'] = 'audio/wav'
          ..bodyBytes = audio;
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    final json = _jsonObject(response.body);
    final results = json?['results'];
    if (results is Map) {
      final channels = results['channels'];
      if (channels is List && channels.isNotEmpty) {
        final first = channels.first;
        if (first is Map) {
          final alternatives = first['alternatives'];
          if (alternatives is List && alternatives.isNotEmpty) {
            final alt = alternatives.first;
            if (alt is Map && alt['transcript'] is String) {
              return alt['transcript'] as String;
            }
          }
        }
      }
    }
    throw const VoiceCallError(VoiceCallErrorKind.failed);
  }

  @override
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final request =
        http.Request(
            'POST',
            Uri.parse(
              'https://api.deepgram.com/v1/speak'
              '?model=aura-2-thalia-en&encoding=linear16&container=wav'
              '&sample_rate=24000',
            ),
          )
          ..headers['Authorization'] = 'Token $apiKey'
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(<String, Object?>{'text': text});
    final response = await voiceRequest(
      client,
      request,
      allowHost: _host,
      timeout: timeout,
    );
    _expectOk(response);
    if (response.body.isEmpty) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
    return (bytes: response.body, fileExtension: 'wav');
  }
}
