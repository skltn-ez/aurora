/// OpenAI-compatible AI provider using POST {url}/chat/completions.
///
/// Tries `response_format: json_schema`, falls back on 400/422 to
/// `json_object`, then plain JSON instructions, and remembers what worked for
/// the life of this provider instance.
library;

import 'dart:convert';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/output_parsing.dart';
import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:aurora/agent/remote/src/own_service.dart';
import 'package:aurora/agent/remote/src/providers.dart';
import 'package:aurora/agent/remote/src/transport.dart';

enum OwnStructuredMode { jsonSchema, jsonObject, plainInstructions }

/// Strips leading/trailing markdown code fences such as ```` ```json ... ``` ````
/// so models that wrap JSON answers still parse cleanly.
String stripJsonFence(String raw) {
  final String trimmed = raw.trim();
  if (!trimmed.startsWith('```')) return raw;
  final int firstNewline = trimmed.indexOf('\n');
  if (firstNewline < 0) return raw;
  final String header = trimmed.substring(3, firstNewline).trim().toLowerCase();
  if (header.isNotEmpty && header != 'json' && header != 'json5') {
    return raw;
  }
  final int lastFence = trimmed.lastIndexOf('```');
  if (lastFence <= firstNewline) return raw;
  return trimmed.substring(firstNewline + 1, lastFence).trim();
}

final class OwnAiProvider implements AiProvider {
  OwnAiProvider({required OwnService serviceConfig, required this.transport})
    : _config = serviceConfig,
      _baseUri = _validatedUri(serviceConfig.url);

  final OwnService _config;
  final AiTransport transport;
  final Uri _baseUri;

  OwnStructuredMode _mode = OwnStructuredMode.jsonSchema;

  /// Exposed for diagnostics/tests only (contains no secret or URL).
  OwnStructuredMode get structuredMode => _mode;

  static Uri _validatedUri(String url) {
    final OwnAddressResult parsed = parseOwnAddress(url);
    if (parsed is OwnAddressValid) return parsed.uri;
    throw const AiError(AiErrorKind.badRequest, service: AiService.own);
  }

  @override
  AiService get service => AiService.own;

  @override
  String toString() => 'OwnAiProvider(key hidden)';

  Map<String, String> get _headers => <String, String>{
    if (_config.key.isNotEmpty) 'authorization': 'Bearer ${_config.key}',
    'content-type': 'application/json',
  };

  @override
  Future<AiUnderstanding> understand(
    AiRequest request, {
    required AnswerQuality quality,
    AiCancelToken? cancel,
  }) async {
    final String? model = _config.ai;
    if (model == null || model.isEmpty) {
      throw const AiError(AiErrorKind.notConfigured, service: AiService.own);
    }
    final String text = await _complete(
      model: model,
      promptText: understandPrompt(request),
      imageBase64: null,
      schema: understandSchema(),
      schemaName: 'aurora_answer',
      cancel: cancel,
    );
    try {
      return parseUnderstanding(
        stripJsonFence(text),
        today: request.today,
        currency: request.currency,
      );
    } on AiError catch (e) {
      throw AiError(e.kind, service: AiService.own);
    }
  }

  @override
  Future<PhotoReading> readPhoto(
    PreparedPhoto photo,
    PhotoKind kind, {
    required AnswerQuality quality,
    required DateTime today,
    required String currency,
    AiCancelToken? cancel,
  }) async {
    final String? model = _config.see;
    if (model == null || model.isEmpty) {
      throw const AiError(AiErrorKind.notConfigured, service: AiService.own);
    }
    final bool food = kind == PhotoKind.food;
    final String text = await _complete(
      model: model,
      promptText:
          '${food ? foodPhotoInstructions : receiptPhotoInstructions} '
          'Reply with the JSON object only.',
      imageBase64: photo.base64,
      schema: food ? foodPhotoSchema() : receiptPhotoSchema(),
      schemaName: food ? 'aurora_food' : 'aurora_receipt',
      cancel: cancel,
    );
    try {
      final String cleaned = stripJsonFence(text);
      return food
          ? parseFoodPhoto(cleaned)
          : parseReceiptPhoto(cleaned, today: today, currency: currency);
    } on AiError catch (e) {
      throw AiError(e.kind, service: AiService.own);
    }
  }

  @override
  Future<void> testKey({AiCancelToken? cancel}) async {
    final AiResponse response = await transport.send(
      service: AiService.own,
      method: 'GET',
      uri: ownEndpointUri(_baseUri, '/models'),
      headers: _headers,
      cancel: cancel,
    );
    if (response.status != 200 &&
        response.status != 404 &&
        response.status != 405) {
      throw failureFor(AiService.own, response);
    }
  }

  Future<String> _complete({
    required String model,
    required String promptText,
    required String? imageBase64,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  }) async {
    final Uri uri = ownEndpointUri(_baseUri, '/chat/completions');
    if (!sameOwnOrigin(uri, _baseUri)) {
      throw const AiError(AiErrorKind.badRequest, service: AiService.own);
    }
    final List<OwnStructuredMode> modes = OwnStructuredMode.values.sublist(
      _mode.index,
    );
    AiResponse? lastResponse;
    for (int i = 0; i < modes.length; i++) {
      final OwnStructuredMode attemptMode = modes[i];
      final String body = _encodeBody(
        model: model,
        mode: attemptMode,
        promptText: promptText,
        imageBase64: imageBase64,
        schema: schema,
        schemaName: schemaName,
      );
      final AiResponse response = await transport.send(
        service: AiService.own,
        method: 'POST',
        uri: uri,
        headers: _headers,
        body: body,
        cancel: cancel,
      );
      lastResponse = response;
      if (response.status == 200) {
        _mode = attemptMode;
        return _extractAnswerText(response);
      }
      final bool canFallback =
          (response.status == 400 || response.status == 422) &&
          i + 1 < modes.length;
      if (!canFallback) {
        throw failureFor(AiService.own, response);
      }
    }
    throw failureFor(AiService.own, lastResponse!);
  }

  String _encodeBody({
    required String model,
    required OwnStructuredMode mode,
    required String promptText,
    required String? imageBase64,
    required Map<String, Object?> schema,
    required String schemaName,
  }) {
    final String instruction = switch (mode) {
      OwnStructuredMode.jsonSchema => promptText,
      OwnStructuredMode.jsonObject =>
        'Reply with one valid JSON object matching this JSON schema: '
            '${jsonEncode(schema)}\n\n$promptText',
      OwnStructuredMode.plainInstructions =>
        'Reply ONLY with one valid JSON object and no surrounding text, '
            'matching this JSON schema: ${jsonEncode(schema)}\n\n$promptText',
    };

    final Object content = imageBase64 == null
        ? instruction
        : <Object?>[
            <String, Object?>{'type': 'text', 'text': instruction},
            <String, Object?>{
              'type': 'image_url',
              'image_url': <String, Object?>{
                'url': 'data:image/jpeg;base64,$imageBase64',
              },
            },
          ];

    final Map<String, Object?> payload = <String, Object?>{
      'model': model,
      'messages': <Object?>[
        <String, Object?>{'role': 'user', 'content': content},
      ],
    };

    switch (mode) {
      case OwnStructuredMode.jsonSchema:
        payload['response_format'] = <String, Object?>{
          'type': 'json_schema',
          'json_schema': <String, Object?>{
            'name': schemaName,
            'strict': true,
            'schema': schema,
          },
        };
      case OwnStructuredMode.jsonObject:
        payload['response_format'] = <String, Object?>{'type': 'json_object'};
      case OwnStructuredMode.plainInstructions:
        break;
    }

    return jsonEncode(payload);
  }

  String _extractAnswerText(AiResponse response) {
    final Map<String, Object?>? json = response.json;
    if (json == null) {
      throw const AiError(AiErrorKind.badResponse, service: AiService.own);
    }
    final Object? choices = json['choices'];
    if (choices is! List<Object?> ||
        choices.isEmpty ||
        choices.first is! Map<String, Object?>) {
      throw const AiError(AiErrorKind.badResponse, service: AiService.own);
    }
    final Map<String, Object?> first = choices.first! as Map<String, Object?>;
    final Object? finish = first['finish_reason'];
    if (finish == 'length') {
      throw const AiError(AiErrorKind.cutOff, service: AiService.own);
    }
    if (finish == 'content_filter') {
      throw const AiError(AiErrorKind.refused, service: AiService.own);
    }
    if (finish != null && finish != 'stop' && finish != 'end_turn') {
      throw const AiError(AiErrorKind.badResponse, service: AiService.own);
    }

    final Object? message = first['message'];
    if (message is! Map<String, Object?>) {
      throw const AiError(AiErrorKind.badResponse, service: AiService.own);
    }
    final Object? refusal = message['refusal'];
    if (refusal is String && refusal.trim().isNotEmpty) {
      throw const AiError(AiErrorKind.refused, service: AiService.own);
    }

    final Object? content = message['content'];
    if (content is String) {
      if (content.trim().isEmpty) {
        throw const AiError(AiErrorKind.badResponse, service: AiService.own);
      }
      return content;
    }
    if (content is List<Object?>) {
      final StringBuffer buf = StringBuffer();
      for (final Object? block in content) {
        if (block is Map<String, Object?> && block['text'] is String) {
          buf.write(block['text']! as String);
        }
      }
      if (buf.isNotEmpty) return buf.toString();
    }
    throw const AiError(AiErrorKind.badResponse, service: AiService.own);
  }
}
