/// Step-by-step connection and capability checks for OpenAI-compatible
/// services. Each check runs only when called by the screen.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:aurora/agent/remote/src/own_models.dart';
import 'package:aurora/agent/remote/src/own_service.dart';
import 'package:aurora/agent/remote/src/own_service_store.dart';
import 'package:aurora/agent/remote/src/transport.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

/// A small picture, green on the left and yellow on the right. A model that
/// cannot see photos may still answer with a guess, so the test asks for both
/// colours instead of taking any answer.
Uint8List tinyTestJpeg() {
  final img.Image image = img.Image(width: 64, height: 64);
  img.fill(image, color: img.ColorRgb8(255, 220, 0));
  img.fillRect(
    image,
    x1: 0,
    y1: 0,
    x2: 31,
    y2: 63,
    color: img.ColorRgb8(0, 150, 50),
  );
  return img.encodeJpg(image, quality: 85);
}

/// Generates 0.5 seconds of 16 kHz mono 16-bit PCM silence as a WAV file.
Uint8List halfSecondSilenceWav() {
  const int sampleRate = 16000;
  const int numChannels = 1;
  const int bitsPerSample = 16;
  const int sampleCount = sampleRate ~/ 2; // 8000 samples = 0.5 s
  const int dataSize = sampleCount * numChannels * (bitsPerSample ~/ 8);
  const int byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
  const int blockAlign = numChannels * (bitsPerSample ~/ 8);

  final ByteData header = ByteData(44);
  // RIFF
  header.setUint32(0, 0x52494646, Endian.big);
  header.setUint32(4, 36 + dataSize, Endian.little);
  // WAVE
  header.setUint32(8, 0x57415645, Endian.big);
  // fmt
  header.setUint32(12, 0x666D7420, Endian.big);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, numChannels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, byteRate, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  // data
  header.setUint32(36, 0x64617461, Endian.big);
  header.setUint32(40, dataSize, Endian.little);

  final Uint8List out = Uint8List(44 + dataSize);
  out.setRange(0, 44, header.buffer.asUint8List());
  return out;
}

/// Tests an OpenAI-compatible service without storing keys in errors or URLs.
final class OwnServiceTester {
  OwnServiceTester({required this.transport, required this.store});

  final AiTransport transport;
  final OwnServiceStore store;

  static final Uint8List _tinyJpeg = tinyTestJpeg();
  static final Uint8List _silenceWav = halfSecondSilenceWav();

  /// Step 1: `GET {url}/models`. Free. 404 or 405 means "no list" (not a failure).
  Future<OwnConnectResult> connect({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    AiCancelToken? cancel,
  }) async {
    final ({_PreparedCall? call, OwnTestStatus? error}) prepared =
        await _prepare(
          url: url,
          key: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (prepared.error != null) {
      return OwnConnectResult(status: prepared.error!);
    }
    final _PreparedCall prep = prepared.call!;

    final Uri modelsUri = ownEndpointUri(prep.valid.uri, '/models');
    final _HttpOutcome res = await _send(
      (Future<void>? abortTrigger) {
        final http.AbortableRequest req = http.AbortableRequest(
          'GET',
          modelsUri,
          abortTrigger: abortTrigger,
        );
        if (prep.key.isNotEmpty) {
          req.headers['Authorization'] = 'Bearer ${prep.key}';
        }
        return req;
      },
      baseUri: prep.valid.uri,
      cancel: cancel,
    );
    if (res.error != null) {
      return OwnConnectResult(status: res.error!);
    }

    final int status = res.status!;
    if (status == 404 || status == 405) {
      return OwnConnectResult(
        status: OwnTestStatus.works,
        url: prep.valid.url,
        name: prep.valid.name,
        isHome: prep.valid.isHome,
        models: const <OwnModel>[],
        hasModelList: false,
      );
    }
    if (status == 200) {
      final List<OwnModel>? models = parseOwnModels(res.body!);
      if (models == null) {
        return const OwnConnectResult(status: OwnTestStatus.failed);
      }
      return OwnConnectResult(
        status: OwnTestStatus.works,
        url: prep.valid.url,
        name: prep.valid.name,
        isHome: prep.valid.isHome,
        models: models,
        hasModelList: true,
      );
    }
    return OwnConnectResult(
      status: _statusFailure(
        status: status,
        body: res.body!,
        hasKey: prep.key.isNotEmpty,
        isModelCall: false,
      ),
    );
  }

  /// Step 2a: one tiny chat request to verify [model] answers.
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async {
    final String m = model.trim();
    if (m.isEmpty) return OwnTestStatus.noSuchModel;
    final ({_PreparedCall? call, OwnTestStatus? error}) prepared =
        await _prepare(
          url: url,
          key: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (prepared.error != null) return prepared.error!;
    final _PreparedCall prep = prepared.call!;

    final Uri uri = ownEndpointUri(prep.valid.uri, '/chat/completions');
    final _HttpOutcome res = await _send(
      (Future<void>? abortTrigger) =>
          _jsonPost(uri, prep.key, <String, Object?>{
            'model': m,
            'messages': <Object?>[
              <String, Object?>{'role': 'user', 'content': 'Reply with OK.'},
            ],
            'max_tokens': 8,
          }, abortTrigger),
      baseUri: prep.valid.uri,
      cancel: cancel,
    );
    if (res.error != null) return res.error!;
    if (res.status == 200) {
      return _hasChatText(res.body!)
          ? OwnTestStatus.works
          : OwnTestStatus.failed;
    }
    return _statusFailure(
      status: res.status!,
      body: res.body!,
      hasKey: prep.key.isNotEmpty,
      isModelCall: true,
    );
  }

  /// Step 2b: one tiny chat request with a very small generated image.
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async {
    final String m = model.trim();
    if (m.isEmpty) return OwnTestStatus.noSuchModel;
    final ({_PreparedCall? call, OwnTestStatus? error}) prepared =
        await _prepare(
          url: url,
          key: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (prepared.error != null) return prepared.error!;
    final _PreparedCall prep = prepared.call!;

    final String b64 = base64Encode(_tinyJpeg);
    final Uri uri = ownEndpointUri(prep.valid.uri, '/chat/completions');
    final _HttpOutcome res = await _send(
      (Future<void>? abortTrigger) =>
          _jsonPost(uri, prep.key, <String, Object?>{
            'model': m,
            'messages': <Object?>[
              <String, Object?>{
                'role': 'user',
                'content': <Object?>[
                  <String, Object?>{
                    'type': 'text',
                    'text':
                        'Which colour is the left half of this picture, and '
                        'which is the right half? Answer with the two '
                        'colours only.',
                  },
                  <String, Object?>{
                    'type': 'image_url',
                    'image_url': <String, Object?>{
                      'url': 'data:image/jpeg;base64,$b64',
                    },
                  },
                ],
              },
            ],
            // Room for a model that thinks before it answers.
            'max_tokens': 400,
          }, abortTrigger),
      baseUri: prep.valid.uri,
      cancel: cancel,
    );
    if (res.error != null) return res.error!;
    if (res.status == 200) {
      if (!_hasChatText(res.body!)) return OwnTestStatus.failed;
      final String said = _chatText(res.body!).toLowerCase();
      // Nothing written within the limit: it answered, but proves nothing.
      if (said.trim().isEmpty) return OwnTestStatus.works;
      return said.contains('green') && said.contains('yellow')
          ? OwnTestStatus.works
          : OwnTestStatus.notSupported;
    }
    return _statusFailure(
      status: res.status!,
      body: res.body!,
      hasKey: prep.key.isNotEmpty,
      isModelCall: true,
      checkNotSupported: true,
    );
  }

  /// Step 2c: speak one short word via `/audio/speech`.
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  }) async {
    final String m = model.trim();
    if (m.isEmpty) {
      return const OwnSpeakCheckResult(status: OwnTestStatus.noSuchModel);
    }
    final ({_PreparedCall? call, OwnTestStatus? error}) prepared =
        await _prepare(
          url: url,
          key: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (prepared.error != null) {
      return OwnSpeakCheckResult(status: prepared.error!);
    }
    final _PreparedCall prep = prepared.call!;

    final String voice = sound.trim().isEmpty ? 'alloy' : sound.trim();
    final Uri uri = ownEndpointUri(prep.valid.uri, '/audio/speech');
    Future<_HttpOutcome> ask(String format) => _send(
      (Future<void>? abortTrigger) =>
          _jsonPost(uri, prep.key, <String, Object?>{
            'model': m,
            'input': 'Hello',
            'voice': voice,
            'response_format': format,
          }, abortTrigger),
      baseUri: prep.valid.uri,
      cancel: cancel,
      maxBytes: 4 * 1024 * 1024,
    );
    _HttpOutcome res = await ask('mp3');
    // Some services only make wav. The voice itself asks the same way.
    if (res.error == null && (res.status == 400 || res.status == 422)) {
      res = await ask('wav');
    }
    if (res.error != null) {
      return OwnSpeakCheckResult(status: res.error!);
    }
    if (res.status == 200) {
      final Uint8List bytes = res.body!;
      if (bytes.isEmpty) {
        return const OwnSpeakCheckResult(status: OwnTestStatus.failed);
      }
      final String ext = _detectAudioExt(bytes, res.contentType);
      return OwnSpeakCheckResult(
        status: OwnTestStatus.works,
        audio: bytes,
        fileExtension: ext,
      );
    }
    return OwnSpeakCheckResult(
      status: _statusFailure(
        status: res.status!,
        body: res.body!,
        hasKey: prep.key.isNotEmpty,
        isModelCall: true,
        checkNotSupported: true,
      ),
    );
  }

  /// Step 2d: send a very short sound via `/audio/transcriptions`.
  /// Uses [audio] (e.g. from [checkSpeaks]) when given, else 0.5 s of silence
  /// WAV. An empty `"text"` in the JSON reply counts as working.
  Future<OwnTestStatus> checkHears({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    Uint8List? audio,
    String fileExtension = 'wav',
    AiCancelToken? cancel,
  }) async {
    final String m = model.trim();
    if (m.isEmpty) return OwnTestStatus.noSuchModel;
    final ({_PreparedCall? call, OwnTestStatus? error}) prepared =
        await _prepare(
          url: url,
          key: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (prepared.error != null) return prepared.error!;
    final _PreparedCall prep = prepared.call!;

    final Uint8List bytes = (audio != null && audio.isNotEmpty)
        ? audio
        : _silenceWav;
    final String ext = (audio != null && audio.isNotEmpty)
        ? fileExtension
        : 'wav';
    final Uri uri = ownEndpointUri(prep.valid.uri, '/audio/transcriptions');
    final _HttpOutcome res = await _send(
      (Future<void>? abortTrigger) {
        final http.AbortableMultipartRequest req =
            http.AbortableMultipartRequest(
                'POST',
                uri,
                abortTrigger: abortTrigger,
              )
              ..fields['model'] = m
              ..fields['response_format'] = 'json'
              ..files.add(
                http.MultipartFile.fromBytes(
                  'file',
                  bytes,
                  filename: 'check.$ext',
                  contentType: http.MediaType(
                    'audio',
                    ext == 'mp3' ? 'mpeg' : ext,
                  ),
                ),
              );
        if (prep.key.isNotEmpty) {
          req.headers['Authorization'] = 'Bearer ${prep.key}';
        }
        return req;
      },
      baseUri: prep.valid.uri,
      cancel: cancel,
    );
    if (res.error != null) return res.error!;
    if (res.status == 200) {
      final Map<String, Object?>? json = _decodeMap(res.body!);
      return (json != null && json['text'] is String)
          ? OwnTestStatus.works
          : OwnTestStatus.failed;
    }
    return _statusFailure(
      status: res.status!,
      body: res.body!,
      hasKey: prep.key.isNotEmpty,
      isModelCall: true,
      checkNotSupported: true,
    );
  }

  Future<({_PreparedCall? call, OwnTestStatus? error})> _prepare({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
  }) async {
    final OwnAddressResult addr = parseOwnAddress(url);
    if (addr is OwnAddressInvalid) {
      return (
        call: null,
        error: addr.problem == OwnAddressProblem.notHttps
            ? OwnTestStatus.notHttps
            : OwnTestStatus.badAddress,
      );
    }
    final OwnAddressValid valid = addr as OwnAddressValid;
    final ({OwnTestStatus? error, String key}) resolved = await store
        .resolveKey(
          normalizedUrl: valid.url,
          rawKey: key,
          existingId: existingId,
          clearKey: clearKey,
        );
    if (resolved.error != null) {
      return (call: null, error: resolved.error);
    }
    return (
      call: _PreparedCall(valid, keyMayTravel(valid.uri) ? resolved.key : ''),
      error: null,
    );
  }

  http.BaseRequest _jsonPost(
    Uri uri,
    String key,
    Map<String, Object?> body,
    Future<void>? abortTrigger,
  ) {
    final http.AbortableRequest req = http.AbortableRequest(
      'POST',
      uri,
      abortTrigger: abortTrigger,
    )..headers['Content-Type'] = 'application/json';
    req.body = jsonEncode(body);
    if (key.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $key';
    }
    return req;
  }

  Future<_HttpOutcome> _send(
    http.BaseRequest Function(Future<void> abortTrigger) build, {
    required Uri baseUri,
    AiCancelToken? cancel,
    int? maxBytes,
  }) async {
    if (cancel?.isCancelled ?? false) {
      return const _HttpOutcome.error(OwnTestStatus.failed);
    }
    final Completer<void> abort = Completer<void>();
    void fireAbort() {
      if (!abort.isCompleted) abort.complete();
    }

    if (cancel != null) {
      cancel.abortTrigger.then((_) => fireAbort());
    }
    final http.BaseRequest request = build(abort.future);
    if (!sameOwnOrigin(request.url, baseUri)) {
      return const _HttpOutcome.error(OwnTestStatus.badAddress);
    }
    request.followRedirects = false;
    final int cap = maxBytes ?? transport.maxResponseBytes;

    Future<_HttpOutcome> run() async {
      final http.StreamedResponse streamed = await transport.client.send(
        request,
      );
      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        await streamed.stream.drain<void>();
        return const _HttpOutcome.error(OwnTestStatus.failed);
      }
      final BytesBuilder bytes = BytesBuilder(copy: false);
      await for (final List<int> chunk in streamed.stream) {
        bytes.add(chunk);
        if (bytes.length > cap) {
          return const _HttpOutcome.error(OwnTestStatus.failed);
        }
      }
      return _HttpOutcome.ok(
        streamed.statusCode,
        bytes.takeBytes(),
        streamed.headers['content-type'],
      );
    }

    final Timer timer = Timer(transport.timeout, fireAbort);
    try {
      final Future<_HttpOutcome> pending = run().timeout(transport.timeout);
      return cancel == null ? await pending : await cancel.race(pending);
    } on AiError {
      return const _HttpOutcome.error(OwnTestStatus.failed);
    } on TimeoutException {
      return const _HttpOutcome.error(OwnTestStatus.offline);
    } on http.RequestAbortedException {
      return _HttpOutcome.error(
        (cancel?.isCancelled ?? false)
            ? OwnTestStatus.failed
            : OwnTestStatus.offline,
      );
    } catch (_) {
      if (cancel?.isCancelled ?? false) {
        return const _HttpOutcome.error(OwnTestStatus.failed);
      }
      return const _HttpOutcome.error(OwnTestStatus.offline);
    } finally {
      timer.cancel();
      if (!abort.isCompleted) abort.complete();
    }
  }

  static String _detectAudioExt(Uint8List bytes, String? contentType) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'wav';
    }
    final String ct = (contentType ?? '').toLowerCase();
    if (ct.contains('wav')) return 'wav';
    return 'mp3';
  }
}

final class _PreparedCall {
  const _PreparedCall(this.valid, this.key);
  final OwnAddressValid valid;
  final String key;
}

final class _HttpOutcome {
  const _HttpOutcome.ok(this.status, this.body, this.contentType)
    : error = null;
  const _HttpOutcome.error(this.error)
    : status = null,
      body = null,
      contentType = null;

  final int? status;
  final Uint8List? body;
  final String? contentType;
  final OwnTestStatus? error;
}

Map<String, Object?>? _decodeMap(Uint8List bytes) {
  try {
    final Object? decoded = jsonDecode(
      utf8.decode(bytes, allowMalformed: true),
    );
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// The words of a chat answer that [_hasChatText] accepted, or ''.
String _chatText(Uint8List body) {
  final Object? choices = _decodeMap(body)?['choices'];
  if (choices is! List<Object?> || choices.isEmpty) return '';
  final Object? first = choices.first;
  final Object? message = first is Map<String, Object?>
      ? first['message']
      : null;
  final Object? content = message is Map<String, Object?>
      ? message['content']
      : null;
  if (content is String) return content;
  if (content is! List<Object?>) return '';
  return <String>[
    for (final Object? part in content)
      if (part is Map<String, Object?> && part['text'] is String)
        part['text']! as String,
  ].join(' ');
}

bool _hasChatText(Uint8List body) {
  final Map<String, Object?>? json = _decodeMap(body);
  if (json == null) return false;
  final Object? choices = json['choices'];
  if (choices is! List<Object?> || choices.isEmpty) return false;
  final Object? first = choices.first;
  if (first is! Map<String, Object?>) return false;
  final Object? msg = first['message'];
  if (msg is! Map<String, Object?>) return false;
  // A model that thinks first can use up the tiny limit before it writes
  // anything. It answered, so it works.
  if (first['finish_reason'] == 'length') return true;
  final Object? content = msg['content'];
  if (content is String) return content.trim().isNotEmpty;
  if (content is List<Object?>) {
    for (final Object? part in content) {
      if (part is Map<String, Object?> &&
          part['text'] is String &&
          (part['text']! as String).trim().isNotEmpty) {
        return true;
      }
    }
  }
  return false;
}

OwnTestStatus _statusFailure({
  required int status,
  required Uint8List body,
  required bool hasKey,
  required bool isModelCall,
  bool checkNotSupported = false,
}) {
  final String text = _errorSummary(body);
  if (status == 401 || status == 403) {
    return hasKey ? OwnTestStatus.badKey : OwnTestStatus.needsKey;
  }
  if (status == 402 || status == 429) {
    return OwnTestStatus.limitReached;
  }
  if (status == 404) {
    return isModelCall ? OwnTestStatus.noSuchModel : OwnTestStatus.failed;
  }
  if (status == 405 || status == 501) {
    return isModelCall ? OwnTestStatus.notSupported : OwnTestStatus.failed;
  }
  if (status == 400 || status == 422) {
    if (_hasAny(text, const ['quota', 'credit', 'billing', 'insufficient'])) {
      return OwnTestStatus.limitReached;
    }
    if (_hasAny(text, const [
      'api key',
      'api_key',
      'api-key',
      'unauthorized',
    ])) {
      return hasKey ? OwnTestStatus.badKey : OwnTestStatus.needsKey;
    }
    if (isModelCall &&
        (_hasAny(text, const [
              'model_not_found',
              'no such model',
              'unknown model',
              'model not found',
            ]) ||
            (text.contains('model') &&
                _hasAny(text, const [
                  'not found',
                  'does not exist',
                  'invalid',
                ])))) {
      return OwnTestStatus.noSuchModel;
    }
    if (checkNotSupported &&
        _hasAny(text, const [
          'not support',
          'unsupported',
          'multimodal',
          'vision',
          'image_url',
          'invalid_image',
          'does not support',
        ])) {
      return OwnTestStatus.notSupported;
    }
    return OwnTestStatus.failed;
  }
  return OwnTestStatus.failed;
}

String _errorSummary(Uint8List body) {
  final Map<String, Object?>? json = _decodeMap(body);
  if (json == null) return '';
  final Object? err = json['error'];
  if (err is! Map<String, Object?>) return '';
  final StringBuffer buf = StringBuffer();
  for (final String k in const ['type', 'code', 'status', 'message']) {
    final Object? v = err[k];
    if (v is String) buf.write(' ${v.toLowerCase()}');
  }
  return buf.toString();
}

bool _hasAny(String text, List<String> terms) =>
    terms.any((String term) => text.contains(term));
