/// Models and result types for user-supplied OpenAI-compatible services.
/// [OwnService.toString] and [OwnServiceView.toString] never expose keys or
/// addresses.
library;

import 'dart:typed_data';

/// What a model on an OpenAI-compatible service can do.
enum OwnModelKind { answers, answersAndPhotos, hears, speaks, unknown }

/// Typed outcome of testing or saving an OpenAI-compatible service.
enum OwnTestStatus {
  works,
  badAddress,
  notHttps,
  needsKey,
  badKey,
  noSuchModel,
  offline,
  limitReached,
  notSupported,
  failed,
}

/// One discovered model and its detected capability.
final class OwnModel {
  const OwnModel({required this.id, required this.kind});

  final String id;
  final OwnModelKind kind;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
  };

  static OwnModel? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final Object? id = raw['id'];
    final Object? kindRaw = raw['kind'];
    if (id is! String || id.trim().isEmpty || kindRaw is! String) return null;
    OwnModelKind? kind;
    for (final OwnModelKind k in OwnModelKind.values) {
      if (k.name == kindRaw) {
        kind = k;
        break;
      }
    }
    if (kind == null) return null;
    return OwnModel(id: id.trim(), kind: kind);
  }

  @override
  bool operator ==(Object other) =>
      other is OwnModel && other.id == id && other.kind == kind;

  @override
  int get hashCode => Object.hash(id, kind);

  @override
  String toString() => 'OwnModel($id, ${kind.name})';
}

/// A saved OpenAI-compatible service, including its optional API key.
/// Never pass directly to UI widgets: expose [toView] instead.
final class OwnService {
  const OwnService({
    required this.id,
    required this.name,
    required this.url,
    required this.key,
    this.found = const <OwnModel>[],
    this.ai,
    this.see,
    this.hear,
    this.say,
    this.sound,
  });

  final String id;
  final String name;
  final String url;

  /// May be empty for home servers that require no key.
  final String key;
  final List<OwnModel> found;

  final String? ai;
  final String? see;
  final String? hear;
  final String? say;
  final String? sound;

  bool get hasKey => key.isNotEmpty;

  /// Public view for screens: never carries the key.
  OwnServiceView toView() => OwnServiceView(
    id: id,
    name: name,
    url: url,
    keyLast4: key.length >= 4 ? key.substring(key.length - 4) : null,
    hasKey: key.isNotEmpty,
    found: List<OwnModel>.unmodifiable(found),
    ai: ai,
    see: see,
    hear: hear,
    say: say,
    sound: sound,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'url': url,
    'key': key,
    'found': found.map((OwnModel m) => m.toJson()).toList(growable: false),
    if (ai != null) 'ai': ai,
    if (see != null) 'see': see,
    if (hear != null) 'hear': hear,
    if (say != null) 'say': say,
    if (sound != null) 'sound': sound,
  };

  @override
  String toString() => 'OwnService($id, $name)';
}

/// What screens read for a saved OpenAI-compatible service: never contains
/// the full key.
final class OwnServiceView {
  const OwnServiceView({
    required this.id,
    required this.name,
    required this.url,
    required this.keyLast4,
    required this.hasKey,
    required this.found,
    this.ai,
    this.see,
    this.hear,
    this.say,
    this.sound,
  });

  final String id;
  final String name;
  final String url;

  /// Last four characters of the saved key, or null when no key is saved (or
  /// shorter than 4 characters).
  final String? keyLast4;
  final bool hasKey;
  final List<OwnModel> found;
  final String? ai;
  final String? see;
  final String? hear;
  final String? say;
  final String? sound;

  @override
  String toString() => 'OwnServiceView($id, $name)';
}

/// Result of `connect(url, key)`.
final class OwnConnectResult {
  const OwnConnectResult({
    required this.status,
    this.url,
    this.name,
    this.isHome = false,
    this.models = const <OwnModel>[],
    this.hasModelList = false,
  });

  final OwnTestStatus status;
  final String? url;
  final String? name;
  final bool isHome;
  final List<OwnModel> models;

  /// False when the server answered 404 or 405 to `/models`.
  final bool hasModelList;

  bool get ok => status == OwnTestStatus.works;

  @override
  String toString() => 'OwnConnectResult(${status.name})';
}

/// Result of `checkSpeaks(model, sound)`.
final class OwnSpeakCheckResult {
  const OwnSpeakCheckResult({
    required this.status,
    this.audio,
    this.fileExtension = 'mp3',
  });

  final OwnTestStatus status;
  final Uint8List? audio;
  final String fileExtension;

  bool get ok => status == OwnTestStatus.works;

  @override
  String toString() => 'OwnSpeakCheckResult(${status.name})';
}

/// Result of saving an [OwnService].
sealed class OwnSaveResult {
  const OwnSaveResult();
}

final class OwnSaveSuccess extends OwnSaveResult {
  const OwnSaveSuccess(this.service);

  final OwnServiceView service;

  @override
  String toString() => 'OwnSaveSuccess(${service.id})';
}

final class OwnSaveFailure extends OwnSaveResult {
  const OwnSaveFailure(this.status);

  final OwnTestStatus status;

  @override
  String toString() => 'OwnSaveFailure(${status.name})';
}
