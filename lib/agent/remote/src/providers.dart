/// The three providers. Each one calls its service with raw HTTP, because Dart
/// has no official SDK for them. Each request asks for JSON that matches a
/// schema, and every answer is validated before the app uses it.
///
/// Docs checked on 2026-12-22 (the URL each class uses is listed here):
///  Claude:
///   - Messages, POST /v1/messages: https://platform.claude.com/docs/en/api/messages/create
///   - Structured outputs (output_config.format): https://platform.claude.com/docs/en/build-with-claude/structured-outputs
///   - Stop reasons: https://platform.claude.com/docs/en/build-with-claude/handling-stop-reasons
///   - Effort (output_config.effort): https://platform.claude.com/docs/en/build-with-claude/effort
///   - Errors: https://platform.claude.com/docs/en/api/errors
///   - Models list, free key check (GET /v1/models): https://platform.claude.com/docs/en/api/models/list
///  OpenAI:
///   - Responses, POST /v1/responses: https://developers.openai.com/api/docs/guides/structured-outputs
///   - Image input (input_image, data URL): https://developers.openai.com/api/docs/guides/images-vision
///   - Models: https://developers.openai.com/api/docs/models
///   - Models list (GET /models): https://developers.openai.com/api/reference/resources/models/methods/list
///  Gemini:
///   - generateContent (POST /v1beta/models/{model}:generateContent):
///     https://aistudio.google.com/api-reference/generate-content
///   - Structured output: https://aistudio.google.com/docs/structured-output
///   - Models: https://aistudio.google.com/docs/models
///   - API key header (x-goog-api-key): https://aistudio.google.com/docs/structured-output
library;

import 'dart:convert';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/output_parsing.dart';
import 'package:aurora/agent/remote/src/transport.dart';

abstract interface class AiProvider {
  AiService get service;

  Future<AiUnderstanding> understand(
    AiRequest request, {
    required AnswerQuality quality,
    AiCancelToken? cancel,
  });

  Future<PhotoReading> readPhoto(
    PreparedPhoto photo,
    PhotoKind kind, {
    required AnswerQuality quality,
    required DateTime today,
    required String currency,
    AiCancelToken? cancel,
  });

  /// Checks a key with the cheapest free call. Throws [AiError] on failure.
  Future<void> testKey({AiCancelToken? cancel});
}

sealed class AiPart {
  const AiPart();
}

final class AiTextPart extends AiPart {
  const AiTextPart(this.text);
  final String text;
}

final class AiImagePart extends AiPart {
  const AiImagePart(this.jpegBase64);
  final String jpegBase64;
}

/// Picks the first id that contains one of [keywords], in keyword order.
String? pickModel(Iterable<String> ids, List<String> keywords) {
  final List<String> list = ids.toList(growable: false);
  for (final String keyword in keywords) {
    for (final String id in list) {
      if (id.contains(keyword)) {
        return id;
      }
    }
  }
  return null;
}

abstract base class _ProviderBase implements AiProvider {
  _ProviderBase({required this.apiKey, required this.transport});

  final String apiKey;
  final AiTransport transport;

  /// Model id for a quality level.
  String modelFor(AnswerQuality quality);

  /// Words used to find a replacement model if the id is refused as unknown.
  List<String> modelKeywords(AnswerQuality quality);

  /// Sends one generation request and returns the raw response.
  Future<AiResponse> generate({
    required String model,
    required AnswerQuality quality,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  });

  /// Reads the answer text from a 200 response, or throws the matching error.
  String answerText(AiResponse response);

  /// Lists model ids for the account. Returns an empty list on failure.
  Future<List<String>> listModelIds({AiCancelToken? cancel});

  /// The free call that proves a key works.
  Future<AiResponse> probe({AiCancelToken? cancel});

  Future<String> _answer({
    required AnswerQuality quality,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  }) async {
    final String first = modelFor(quality);
    AiResponse response = await generate(
      model: first,
      quality: quality,
      parts: parts,
      schema: schema,
      schemaName: schemaName,
      cancel: cancel,
    );
    if (response.status == 404) {
      // The model was refused as unknown: list the models and try a suitable one.
      final String? replacement = pickModel(
        await listModelIds(cancel: cancel),
        modelKeywords(quality),
      );
      if (replacement != null && replacement != first) {
        response = await generate(
          model: replacement,
          quality: quality,
          parts: parts,
          schema: schema,
          schemaName: schemaName,
          cancel: cancel,
        );
      }
    }
    if (response.status != 200) {
      throw failureFor(service, response);
    }
    return answerText(response);
  }

  @override
  Future<AiUnderstanding> understand(
    AiRequest request, {
    required AnswerQuality quality,
    AiCancelToken? cancel,
  }) async {
    final String text = await _answer(
      quality: quality,
      parts: <AiPart>[AiTextPart(understandPrompt(request))],
      schema: understandSchema(),
      schemaName: 'aurora_answer',
      cancel: cancel,
    );
    try {
      return parseUnderstanding(
        text,
        today: request.today,
        currency: request.currency,
      );
    } on AiError catch (e) {
      throw AiError(e.kind, service: service);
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
    final bool food = kind == PhotoKind.food;
    final String text = await _answer(
      quality: quality,
      parts: <AiPart>[
        AiImagePart(photo.base64),
        AiTextPart(
          '${food ? foodPhotoInstructions : receiptPhotoInstructions} '
          'Reply with the JSON object only.',
        ),
      ],
      schema: food ? foodPhotoSchema() : receiptPhotoSchema(),
      schemaName: food ? 'aurora_food' : 'aurora_receipt',
      cancel: cancel,
    );
    try {
      return food
          ? parseFoodPhoto(text)
          : parseReceiptPhoto(text, today: today, currency: currency);
    } on AiError catch (e) {
      throw AiError(e.kind, service: service);
    }
  }

  @override
  Future<void> testKey({AiCancelToken? cancel}) async {
    final AiResponse response = await probe(cancel: cancel);
    if (response.status != 200) {
      throw failureFor(service, response);
    }
  }
}

Map<String, Object?> _decode(AiResponse response, AiService service) {
  final Map<String, Object?>? json = response.json;
  if (json == null) {
    throw AiError(AiErrorKind.badResponse, service: service);
  }
  return json;
}

// ---------------------------------------------------------------------------

/// Claude. Model ids: claude-opus-5-5 (Smarter), claude-sonnet-5-5 (Balanced),
/// claude-haiku-5-5 (Faster). No temperature, top_p or forced tool_choice.
final class ClaudeProvider extends _ProviderBase {
  ClaudeProvider({required super.apiKey, required super.transport});

  static final Uri _messages = Uri.https('api.anthropic.com', '/v1/messages');
  static final Uri _models = Uri.https('api.anthropic.com', '/v1/models', {
    'limit': '100',
  });
  static const String _apiVersion = '2026-10-21';

  @override
  AiService get service => AiService.claude;

  @override
  String toString() => 'ClaudeProvider(key hidden)';

  @override
  String modelFor(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => 'claude-opus-5-5',
    AnswerQuality.mid => 'claude-sonnet-5-5',
    AnswerQuality.low => 'claude-haiku-5-5',
  };

  @override
  List<String> modelKeywords(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => const ['opus'],
    AnswerQuality.mid => const ['sonnet'],
    AnswerQuality.low => const ['haiku'],
  };

  String _effort(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => 'high',
    AnswerQuality.mid => 'medium',
    AnswerQuality.low => 'low',
  };

  Map<String, String> get _headers => <String, String>{
    'x-api-key': apiKey,
    'anthropic-version': _apiVersion,
    'content-type': 'application/json',
  };

  @override
  Future<AiResponse> generate({
    required String model,
    required AnswerQuality quality,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  }) {
    final List<Object?> content = parts
        .map<Object?>(
          (AiPart part) => switch (part) {
            AiTextPart(:final String text) => <String, Object?>{
              'type': 'text',
              'text': text,
            },
            AiImagePart(:final String jpegBase64) => <String, Object?>{
              'type': 'image',
              'source': <String, Object?>{
                'type': 'base64',
                'media_type': 'image/jpeg',
                'data': jpegBase64,
              },
            },
          },
        )
        .toList(growable: false);
    final String body = jsonEncode(<String, Object?>{
      'model': model,
      'max_tokens': 8192,
      'messages': <Object?>[
        <String, Object?>{'role': 'user', 'content': content},
      ],
      'output_config': <String, Object?>{
        'effort': _effort(quality),
        'format': <String, Object?>{'type': 'json_schema', 'schema': schema},
      },
    });
    return transport.send(
      service: service,
      method: 'POST',
      uri: _messages,
      headers: _headers,
      body: body,
      cancel: cancel,
    );
  }

  @override
  String answerText(AiResponse response) {
    final Map<String, Object?> json = _decode(response, service);
    switch (json['stop_reason']) {
      case 'end_turn':
        break;
      case 'refusal':
        throw AiError(AiErrorKind.refused, service: service);
      case 'max_tokens' || 'model_context_window_exceeded':
        throw AiError(AiErrorKind.cutOff, service: service);
      default:
        // schema_enforcement_failed, pause_turn, tool_use and anything unknown.
        throw AiError(AiErrorKind.badResponse, service: service);
    }
    final Object? content = json['content'];
    if (content is! List<Object?>) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final StringBuffer text = StringBuffer();
    for (final Object? block in content) {
      if (block is Map<String, Object?> &&
          block['type'] == 'text' &&
          block['text'] is String) {
        text.write(block['text']! as String);
      }
    }
    if (text.isEmpty) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    return text.toString();
  }

  @override
  Future<List<String>> listModelIds({AiCancelToken? cancel}) async {
    try {
      final AiResponse response = await transport.send(
        service: service,
        method: 'GET',
        uri: _models,
        headers: _headers,
        cancel: cancel,
      );
      return _idsIn(response.json, 'data', 'id');
    } on AiError {
      return const <String>[];
    }
  }

  @override
  Future<AiResponse> probe({AiCancelToken? cancel}) => transport.send(
    service: service,
    method: 'GET',
    uri: _models,
    headers: _headers,
    cancel: cancel,
  );
}

// ---------------------------------------------------------------------------

/// OpenAI through the Responses API. Model ids follow the models page:
/// gpt-6.3-astra (Smarter), gpt-6.2-sol (Balanced), gpt-6-luna (Faster).
final class OpenAiProvider extends _ProviderBase {
  OpenAiProvider({required super.apiKey, required super.transport});

  static final Uri _responses = Uri.https('api.openai.com', '/v1/responses');
  static final Uri _models = Uri.https('api.openai.com', '/v1/models');

  @override
  AiService get service => AiService.openai;

  @override
  String toString() => 'OpenAiProvider(key hidden)';

  @override
  String modelFor(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => 'gpt-6.3-astra',
    AnswerQuality.mid => 'gpt-6.2-sol',
    AnswerQuality.low => 'gpt-6-luna',
  };

  @override
  List<String> modelKeywords(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => const ['astra', 'pro'],
    AnswerQuality.mid => const ['sol'],
    AnswerQuality.low => const ['luna', 'nano', 'mini'],
  };

  Map<String, String> get _headers => <String, String>{
    'authorization': 'Bearer $apiKey',
    'content-type': 'application/json',
  };

  @override
  Future<AiResponse> generate({
    required String model,
    required AnswerQuality quality,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  }) {
    final List<Object?> content = parts
        .map<Object?>(
          (AiPart part) => switch (part) {
            AiTextPart(:final String text) => <String, Object?>{
              'type': 'input_text',
              'text': text,
            },
            AiImagePart(:final String jpegBase64) => <String, Object?>{
              'type': 'input_image',
              'image_url': 'data:image/jpeg;base64,$jpegBase64',
              'detail': 'auto',
            },
          },
        )
        .toList(growable: false);
    final String body = jsonEncode(<String, Object?>{
      'model': model,
      'input': <Object?>[
        <String, Object?>{'role': 'user', 'content': content},
      ],
      'text': <String, Object?>{
        'format': <String, Object?>{
          'type': 'json_schema',
          'name': schemaName,
          'schema': schema,
          'strict': true,
        },
      },
    });
    return transport.send(
      service: service,
      method: 'POST',
      uri: _responses,
      headers: _headers,
      body: body,
      cancel: cancel,
    );
  }

  @override
  String answerText(AiResponse response) {
    final Map<String, Object?> json = _decode(response, service);
    if (json['status'] == 'incomplete') {
      final Object? details = json['incomplete_details'];
      final bool byLength =
          details is Map<String, Object?> &&
          details['reason'] == 'max_output_tokens';
      throw AiError(
        byLength ? AiErrorKind.cutOff : AiErrorKind.badResponse,
        service: service,
      );
    }
    if (json['status'] != 'completed') {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final Object? output = json['output'];
    if (output is! List<Object?>) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final StringBuffer text = StringBuffer();
    for (final Object? item in output) {
      if (item is! Map<String, Object?> || item['type'] != 'message') {
        continue;
      }
      final Object? parts = item['content'];
      if (parts is! List<Object?>) {
        continue;
      }
      for (final Object? part in parts) {
        if (part is! Map<String, Object?>) {
          continue;
        }
        if (part['type'] == 'refusal') {
          throw AiError(AiErrorKind.refused, service: service);
        }
        if (part['type'] == 'output_text' && part['text'] is String) {
          text.write(part['text']! as String);
        }
      }
    }
    if (text.isEmpty) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    return text.toString();
  }

  @override
  Future<List<String>> listModelIds({AiCancelToken? cancel}) async {
    try {
      final AiResponse response = await probe(cancel: cancel);
      return _idsIn(response.json, 'data', 'id');
    } on AiError {
      return const <String>[];
    }
  }

  @override
  Future<AiResponse> probe({AiCancelToken? cancel}) => transport.send(
    service: service,
    method: 'GET',
    uri: _models,
    headers: _headers,
    cancel: cancel,
  );
}

// ---------------------------------------------------------------------------

/// Gemini through generateContent. The key goes in a header, never the URL.
/// Model ids follow the models page: gemini-4-carbon (Smarter),
/// gemini-3.8-flash (Balanced), gemini-3.5-flash-lite (Faster).
final class GeminiProvider extends _ProviderBase {
  GeminiProvider({required super.apiKey, required super.transport});

  static const String _host = 'generativelanguage.googleapis.com';

  @override
  AiService get service => AiService.gemini;

  @override
  String toString() => 'GeminiProvider(key hidden)';

  @override
  String modelFor(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => 'gemini-4-carbon',
    AnswerQuality.mid => 'gemini-3.8-flash',
    AnswerQuality.low => 'gemini-3.5-flash-lite',
  };

  @override
  List<String> modelKeywords(AnswerQuality quality) => switch (quality) {
    AnswerQuality.high => const ['carbon', 'pro'],
    AnswerQuality.mid => const ['3.8-flash', 'flash'],
    AnswerQuality.low => const ['flash-lite', 'lite'],
  };

  Map<String, String> get _headers => <String, String>{
    'x-goog-api-key': apiKey,
    'content-type': 'application/json',
  };

  @override
  Future<AiResponse> generate({
    required String model,
    required AnswerQuality quality,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    required String schemaName,
    AiCancelToken? cancel,
  }) {
    final List<Object?> wire = parts
        .map<Object?>(
          (AiPart part) => switch (part) {
            AiTextPart(:final String text) => <String, Object?>{'text': text},
            AiImagePart(:final String jpegBase64) => <String, Object?>{
              'inlineData': <String, Object?>{
                'mimeType': 'image/jpeg',
                'data': jpegBase64,
              },
            },
          },
        )
        .toList(growable: false);
    final String body = jsonEncode(<String, Object?>{
      'contents': <Object?>[
        <String, Object?>{'role': 'user', 'parts': wire},
      ],
      'generationConfig': <String, Object?>{
        'responseMimeType': 'application/json',
        'responseJsonSchema': schema,
        'maxOutputTokens': 4096,
      },
    });
    return transport.send(
      service: service,
      method: 'POST',
      uri: Uri.https(_host, '/v1beta/models/$model:generateContent'),
      headers: _headers,
      body: body,
      cancel: cancel,
    );
  }

  @override
  String answerText(AiResponse response) {
    final Map<String, Object?> json = _decode(response, service);
    final Object? feedback = json['promptFeedback'];
    if (feedback is Map<String, Object?> &&
        feedback['blockReason'] is String &&
        feedback['blockReason'] != 'BLOCK_REASON_UNSPECIFIED') {
      throw AiError(AiErrorKind.refused, service: service);
    }
    final Object? candidates = json['candidates'];
    if (candidates is! List<Object?> ||
        candidates.isEmpty ||
        candidates.first is! Map<String, Object?>) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final Map<String, Object?> first =
        candidates.first! as Map<String, Object?>;
    switch (first['finishReason']) {
      case 'STOP':
        break;
      case 'MAX_TOKENS':
        throw AiError(AiErrorKind.cutOff, service: service);
      case 'SAFETY' ||
          'RECITATION' ||
          'BLOCKLIST' ||
          'PROHIBITED_CONTENT' ||
          'SPII' ||
          'IMAGE_SAFETY' ||
          'IMAGE_PROHIBITED_CONTENT':
        throw AiError(AiErrorKind.refused, service: service);
      default:
        throw AiError(AiErrorKind.badResponse, service: service);
    }
    final Object? content = first['content'];
    if (content is! Map<String, Object?>) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final Object? parts = content['parts'];
    if (parts is! List<Object?>) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    final StringBuffer text = StringBuffer();
    for (final Object? part in parts) {
      if (part is Map<String, Object?> &&
          part['thought'] != true &&
          part['text'] is String) {
        text.write(part['text']! as String);
      }
    }
    if (text.isEmpty) {
      throw AiError(AiErrorKind.badResponse, service: service);
    }
    return text.toString();
  }

  @override
  Future<List<String>> listModelIds({AiCancelToken? cancel}) async {
    try {
      final AiResponse response = await probe(cancel: cancel);
      return _idsIn(response.json, 'models', 'name')
          .map(
            (String name) =>
                name.startsWith('models/') ? name.substring(7) : name,
          )
          .toList(growable: false);
    } on AiError {
      return const <String>[];
    }
  }

  /// Google lists its models even for a project it blocks, so the list alone
  /// proves nothing: ask one tiny question too. Only a refusal of the key or
  /// its project fails the test; a busy service does not.
  @override
  Future<void> testKey({AiCancelToken? cancel}) async {
    await super.testKey(cancel: cancel);
    final String model = modelFor(AnswerQuality.mid);
    final AiResponse response = await transport.send(
      service: service,
      method: 'POST',
      uri: Uri.https(_host, '/v1beta/models/$model:generateContent'),
      headers: _headers,
      body: jsonEncode(<String, Object?>{
        'contents': <Object?>[
          <String, Object?>{
            'role': 'user',
            'parts': <Object?>[
              <String, Object?>{'text': 'Hi'},
            ],
          },
        ],
        'generationConfig': <String, Object?>{'maxOutputTokens': 1},
      }),
      cancel: cancel,
    );
    if (response.status == 200) return;
    final AiError failure = failureFor(service, response);
    if (failure.kind == AiErrorKind.badKey ||
        failure.kind == AiErrorKind.accessBlocked) {
      throw failure;
    }
  }

  @override
  Future<AiResponse> probe({AiCancelToken? cancel}) => transport.send(
    service: service,
    method: 'GET',
    uri: Uri.https(_host, '/v1beta/models', {'pageSize': '100'}),
    headers: _headers,
    cancel: cancel,
  );
}

List<String> _idsIn(Map<String, Object?>? json, String listKey, String idKey) {
  final Object? list = json?[listKey];
  if (list is! List<Object?>) {
    return const <String>[];
  }
  final List<String> ids = <String>[];
  for (final Object? entry in list) {
    if (entry is Map<String, Object?> && entry[idKey] is String) {
      ids.add(entry[idKey]! as String);
    }
  }
  return ids;
}
