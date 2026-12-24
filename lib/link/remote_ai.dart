/// The browser's [AiAgent]. It sends the call over the live link to the
/// phone's real agent, so keys and service choices never leave the phone.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/link/link_codec.dart';

/// One call to the phone. Implemented by the live WebSocket connection.
abstract interface class LinkCaller {
  Future<Object?> call(
    String call,
    Map<String, Object?> args, {
    AiCancelToken? cancel,
  });
}

/// The request was cancelled by the user before the phone answered.
final class LinkCancelled implements Exception {
  const LinkCancelled();
}

/// The socket closed before the phone answered.
final class LinkLost implements Exception {
  const LinkLost();
}

final class RemoteAi implements AiAgent {
  const RemoteAi(this.caller);

  final LinkCaller caller;

  @override
  Future<RemoteOutcome<AiUnderstanding>> understand(
    AiRequest request, {
    AiCancelToken? cancel,
    Duration? limit,
  }) async {
    try {
      final Object? result = await caller.call('understand', <String, Object?>{
        'request': encodeAiRequest(request),
        'limitMs': limit?.inMilliseconds,
      }, cancel: cancel);
      return decodeUnderstandingOutcome(result);
    } on LinkCancelled {
      return const RemoteCancelled<AiUnderstanding>();
    } on LinkLost {
      rethrow;
    }
  }

  @override
  Future<RemoteOutcome<PhotoReading>> readPhoto(
    Uint8List rawImage,
    PhotoKind kind, {
    required DateTime today,
    String currency = 'Rs',
    AiCancelToken? cancel,
  }) async {
    try {
      final Object? result = await caller.call('readPhoto', <String, Object?>{
        'image': linkEncodeValue(rawImage),
        'kind': kind.name,
        'today': today.toIso8601String(),
        'currency': currency,
      }, cancel: cancel);
      return decodePhotoOutcome(result);
    } on LinkCancelled {
      return const RemoteCancelled<PhotoReading>();
    } on LinkLost {
      rethrow;
    }
  }

  @override
  Future<List<AiService>> order([
    RemoteOptions? options,
    bool photo = false,
  ]) async {
    // The phone's own options always apply.
    try {
      final Object? result = await caller.call('order', <String, Object?>{
        'photo': photo,
      });
      if (result is! List) return const <AiService>[];
      return <AiService>[
        for (final Object? name in result)
          AiService.values.byName(name as String),
      ];
    } catch (_) {
      return const <AiService>[];
    }
  }
}
