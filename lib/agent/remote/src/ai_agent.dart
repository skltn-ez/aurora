/// What the assistant engine needs from an AI service. On the phone this is
/// [RemoteAgent]. In a browser it is [RemoteAi], which sends the call over the
/// link to the phone's own agent.
///
/// The outcome types live here with the interface, so a browser can use them
/// without pulling in the phone's isolate support.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/ai_common.dart';

sealed class RemoteOutcome<T> {
  const RemoteOutcome();
}

/// An answer, and the service that gave it.
final class RemoteAnswered<T> extends RemoteOutcome<T> {
  const RemoteAnswered(this.service, this.value);

  final AiService service;
  final T value;
}

/// The service refused. Never retried with another key.
final class RemoteRefused<T> extends RemoteOutcome<T> {
  const RemoteRefused(this.service);

  final AiService service;
}

enum RemoteUnavailableReason {
  /// No key is saved.
  noKey,

  /// The phone could not reach the service.
  offline,
  timeout,

  /// Every saved key failed with an error that allows a fallback.
  allKeysFailed,

  /// Another error, such as a cut-off or unreadable answer.
  failed,
}

/// The caller should use the built-in parser. [message] is safe to show.
final class RemoteUnavailable<T> extends RemoteOutcome<T> {
  const RemoteUnavailable(
    this.reason,
    this.message, {
    this.service,
    this.keyRefused = false,
  });

  final RemoteUnavailableReason reason;
  final String message;
  final AiService? service;

  /// The service turned the saved key down, so a photo would fail too.
  final bool keyRefused;
}

final class RemoteCancelled<T> extends RemoteOutcome<T> {
  const RemoteCancelled();
}

/// The settings the agent needs for one message. Read again for every
/// message, so a change in Settings applies at the next message.
final class RemoteOptions {
  const RemoteOptions({
    this.quality = AnswerQuality.mid,
    this.keyFallback = true,
    this.preferred,
    this.builtIn = false,
    this.ownServiceId,
  });

  /// From the `answerQuality` setting.
  final AnswerQuality quality;

  /// From the `keyFallback` setting. When false, only the first key is tried.
  final bool keyFallback;

  /// The provider the user picked, if any. Tried first when its key is saved.
  final AiService? preferred;

  /// "Built in" was chosen: no service is called, even when a key is saved.
  final bool builtIn;

  /// The id of the chosen OpenAI-compatible service when [preferred] is
  /// [AiService.own].
  final String? ownServiceId;
}

abstract interface class AiAgent {
  Future<RemoteOutcome<AiUnderstanding>> understand(
    AiRequest request, {
    AiCancelToken? cancel,
    Duration? limit,
  });

  Future<RemoteOutcome<PhotoReading>> readPhoto(
    Uint8List rawImage,
    PhotoKind kind, {
    required DateTime today,
    String currency = 'Rs',
    AiCancelToken? cancel,
  });

  Future<List<AiService>> order([RemoteOptions? options, bool photo = false]);
}
