/// Reads model lists from OpenAI-compatible `/models` responses and classifies
/// each model by what it can do.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/own_service.dart';

/// Parses a model list body from `/models`. Returns `null` when the body is
/// not a recognizable model list.
List<OwnModel>? parseOwnModels(Uint8List body) {
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(body, allowMalformed: true));
  } on FormatException {
    return null;
  }
  final List<Object?>? items = switch (decoded) {
    Map<String, Object?> m when m['data'] is List<Object?> =>
      m['data']! as List<Object?>,
    Map<String, Object?> m when m['models'] is List<Object?> =>
      m['models']! as List<Object?>,
    List<Object?> l => l,
    _ => null,
  };
  if (items == null) return null;

  final List<OwnModel> out = <OwnModel>[];
  final Set<String> seen = <String>{};
  for (final Object? entry in items) {
    if (entry is! Map<String, Object?>) continue;
    final Object? rawId = entry['id'] ?? entry['name'];
    if (rawId is! String) continue;
    final String id = rawId.trim();
    if (id.isEmpty || !seen.add(id)) continue;
    final OwnModelKind? kind = classifyOwnModel(id, entry);
    if (kind == null) continue; // Leave out embedding/moderation/image-gen.
    out.add(OwnModel(id: id, kind: kind));
  }
  return List<OwnModel>.unmodifiable(out);
}

/// Classifies a model from its metadata (`architecture.input_modalities`,
/// `output_modalities`, `modality`, `capabilities`), else well-known name
/// parts, else `unknown`. Returns `null` to omit embedding/moderation/image-gen.
OwnModelKind? classifyOwnModel(String id, Map<String, Object?> entry) {
  final Map<String, Object?>? arch =
      entry['architecture'] is Map<String, Object?>
      ? entry['architecture']! as Map<String, Object?>
      : null;

  final Set<String> inMods = <String>{
    ..._stringList(arch?['input_modalities']),
    ..._stringList(entry['input_modalities']),
  };
  final Set<String> outMods = <String>{
    ..._stringList(arch?['output_modalities']),
    ..._stringList(entry['output_modalities']),
  };

  final Object? modality = arch?['modality'] ?? entry['modality'];
  if (modality is String && modality.contains('->')) {
    final List<String> halves = modality.split('->');
    for (final String m in halves[0].split('+')) {
      final String t = m.trim().toLowerCase();
      if (t.isNotEmpty) inMods.add(t);
    }
    for (final String m in halves[1].split('+')) {
      final String t = m.trim().toLowerCase();
      if (t.isNotEmpty) outMods.add(t);
    }
  }

  final Object? caps = entry['capabilities'];
  if (caps is Map<String, Object?> && caps['vision'] == true) {
    inMods.add('image');
    inMods.add('text');
  } else if (caps is List<Object?>) {
    for (final Object? c in caps) {
      if (c is String && c.toLowerCase() == 'vision') {
        inMods.add('image');
        inMods.add('text');
      }
    }
  }

  if (inMods.isNotEmpty || outMods.isNotEmpty) {
    if (outMods.contains('embedding') ||
        outMods.contains('embeddings') ||
        inMods.contains('embedding')) {
      return null;
    }
    if (outMods.contains('image') && !outMods.contains('text')) {
      return null;
    }
    if (outMods.contains('audio') && !outMods.contains('text')) {
      return OwnModelKind.speaks;
    }
    if (inMods.contains('audio') &&
        !inMods.contains('text') &&
        (outMods.isEmpty || outMods.contains('text'))) {
      return OwnModelKind.hears;
    }
    if (inMods.contains('image') &&
        (outMods.isEmpty || outMods.contains('text'))) {
      return OwnModelKind.answersAndPhotos;
    }
    if (inMods.contains('text') &&
        (outMods.isEmpty || outMods.contains('text'))) {
      return OwnModelKind.answers;
    }
  }

  final String lower = id.toLowerCase();
  if (_hasAny(lower, const [
    'embedding',
    'embed-',
    '-embed',
    'moderation',
    'dall-e',
    'imagen',
    'stable-diffusion',
    'flux',
    'image-gen',
    'image_gen',
    'image-generation',
    'text-to-image',
    'gpt-image',
  ])) {
    return null;
  }
  if (_hasAny(lower, const [
    'whisper',
    'transcribe',
    'stt',
    'speech-to-text',
    'speech_to_text',
  ])) {
    return OwnModelKind.hears;
  }
  if (_hasAny(lower, const [
    'tts',
    'speech',
    'text-to-speech',
    'text_to_speech',
  ])) {
    return OwnModelKind.speaks;
  }
  return OwnModelKind.unknown;
}

Iterable<String> _stringList(Object? raw) {
  if (raw is! List<Object?>) return const <String>[];
  return raw.whereType<String>().map((String s) => s.trim().toLowerCase());
}

bool _hasAny(String text, List<String> terms) =>
    terms.any((String term) => text.contains(term));
