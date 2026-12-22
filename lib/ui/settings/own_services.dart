/// Port for user-supplied OpenAI-compatible services (the "own service" layer).
///
/// Screens see only [OwnServiceView] values, never a saved key. The default
/// is unavailable and honest: no services, and every action fails.
library;

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../agent/remote/remote_agent.dart';

/// A removed OpenAI-compatible service that Undo can put back. It never
/// exposes the key or address.
abstract class OwnServiceRemoval {
  /// True when a service was actually removed.
  bool get removed;

  /// Restores the removed service, its key and its choices. Safe to call more
  /// than once; a later call returns false.
  Future<bool> restore();
}

/// Saved OpenAI-compatible services: views, connection and model checks,
/// saving and removing. Screens only ever see [OwnServiceView] values, never a
/// saved key.
abstract class OwnServicesPort {
  /// Every saved service, in display order.
  Future<List<OwnServiceView>> list();

  /// Changes to the saved services. The stream does not replay the current
  /// list, so seed from [list] first.
  Stream<List<OwnServiceView>> watch();

  /// Step 1: fetch the model list from [url]. Free; no model is called.
  Future<OwnConnectResult> connect({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    AiCancelToken? cancel,
  });

  /// Step 2a: one tiny chat request to verify [model] answers.
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  });

  /// Step 2b: one tiny chat request with an image.
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  });

  /// Step 2c: one short speech request.
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  });

  /// Step 2d: one short transcription request.
  Future<OwnTestStatus> checkHears({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    Uint8List? audio,
    String fileExtension = 'wav',
    AiCancelToken? cancel,
  });

  /// Saves or updates a service. [updateAi] and [updateVoice] say which
  /// choices this save replaces; the other side stays as it was.
  Future<OwnSaveResult> save({
    String? id,
    required String url,
    String? key,
    bool clearKey = false,
    String? name,
    List<OwnModel>? found,
    bool updateAi = false,
    String? ai,
    String? see,
    bool updateVoice = false,
    String? hear,
    String? say,
    String? sound,
  });

  /// Removes [id] and returns a handle that can restore it, or null when no
  /// such service exists.
  Future<OwnServiceRemoval?> remove(String id);
}

/// Default [OwnServicesPort]: no services, and every action reports that it
/// could not run.
class UnavailableOwnServicesPort implements OwnServicesPort {
  const UnavailableOwnServicesPort();

  @override
  Future<List<OwnServiceView>> list() async => const <OwnServiceView>[];

  @override
  Stream<List<OwnServiceView>> watch() =>
      Stream<List<OwnServiceView>>.value(const <OwnServiceView>[]);

  @override
  Future<OwnConnectResult> connect({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    AiCancelToken? cancel,
  }) async => const OwnConnectResult(status: OwnTestStatus.failed);

  @override
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;

  @override
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;

  @override
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  }) async => const OwnSpeakCheckResult(status: OwnTestStatus.failed);

  @override
  Future<OwnTestStatus> checkHears({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    Uint8List? audio,
    String fileExtension = 'wav',
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;

  @override
  Future<OwnSaveResult> save({
    String? id,
    required String url,
    String? key,
    bool clearKey = false,
    String? name,
    List<OwnModel>? found,
    bool updateAi = false,
    String? ai,
    String? see,
    bool updateVoice = false,
    String? hear,
    String? say,
    String? sound,
  }) async => const OwnSaveFailure(OwnTestStatus.failed);

  @override
  Future<OwnServiceRemoval?> remove(String id) async => null;
}

/// The own-service port Settings reads. A real package overrides this.
final ownServicesPortProvider = Provider<OwnServicesPort>(
  (ref) => const UnavailableOwnServicesPort(),
);
