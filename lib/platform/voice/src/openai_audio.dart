/// The OpenAI audio calls, shared by OpenAI itself and by a user's own
/// OpenAI-compatible service: one multipart upload to `/audio/transcriptions`
/// and one JSON request to `/audio/speech`. The key, when there is one, goes
/// only in the Authorization header.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/http.dart';
import 'package:http/http.dart' as http;

/// Uploads [audio] to [uri] and returns the words.
Future<String> openAiStyleTranscribe({
  required http.Client client,
  required Uri uri,
  required String? apiKey,
  required String model,
  required Uint8List audio,
  required String fileName,
  required bool Function(String host) allowHost,
  required Duration timeout,
  Uri? pinnedOrigin,
}) async {
  final http.MultipartRequest request = http.MultipartRequest('POST', uri)
    ..fields['model'] = model
    ..fields['response_format'] = 'json'
    ..files.add(
      http.MultipartFile.fromBytes(
        'file',
        audio,
        filename: fileName,
        contentType: http.MediaType('audio', 'wav'),
      ),
    );
  _authorize(request, apiKey);
  final VoiceCallResponse response = await voiceRequest(
    client,
    request,
    allowHost: allowHost,
    pinnedOrigin: pinnedOrigin,
    timeout: timeout,
  );
  expectStatusOk(response);
  final Object? text = jsonObjectOf(response.body)?['text'];
  if (text is! String) {
    throw const VoiceCallError(VoiceCallErrorKind.failed);
  }
  return text;
}

/// Asks [uri] to read [text] aloud and returns the mp3 bytes. A service that
/// refuses the request is asked once more for wav, the only format some have.
Future<({Uint8List bytes, String fileExtension})> openAiStyleSpeak({
  required http.Client client,
  required Uri uri,
  required String? apiKey,
  required String model,
  required String voice,
  required String text,
  required bool Function(String host) allowHost,
  required Duration timeout,
  Uri? pinnedOrigin,
}) async {
  Future<VoiceCallResponse> ask(String format) {
    final http.Request request = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(<String, Object?>{
        'model': model,
        'input': text,
        'voice': voice,
        'response_format': format,
      });
    _authorize(request, apiKey);
    return voiceRequest(
      client,
      request,
      allowHost: allowHost,
      pinnedOrigin: pinnedOrigin,
      timeout: timeout,
    );
  }

  String format = 'mp3';
  VoiceCallResponse response = await ask(format);
  if (response.status == 400 || response.status == 422) {
    format = 'wav';
    response = await ask(format);
  }
  expectStatusOk(response);
  if (response.body.isEmpty) {
    throw const VoiceCallError(VoiceCallErrorKind.failed);
  }
  return (bytes: response.body, fileExtension: format);
}

void _authorize(http.BaseRequest request, String? apiKey) {
  if (apiKey != null && apiKey.isNotEmpty) {
    request.headers['Authorization'] = 'Bearer $apiKey';
  }
}
