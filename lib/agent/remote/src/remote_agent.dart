/// Chooses a provider from the saved keys and settings, and runs one request.
///
/// It never reads the database. Memory facts and app data come in as
/// parameters. When no answer is possible, it returns a typed outcome so the
/// caller uses the built-in parser instead.
library;

import 'dart:isolate';
import 'dart:typed_data';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:aurora/agent/remote/src/key_vault.dart';
import 'package:aurora/agent/remote/src/photo_prep.dart';
import 'package:aurora/agent/remote/src/providers.dart';
import 'package:aurora/agent/remote/src/transport.dart';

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
  const RemoteUnavailable(this.reason, this.message, {this.service});

  final RemoteUnavailableReason reason;
  final String message;
  final AiService? service;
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
  });

  /// From the `answerQuality` setting.
  final AnswerQuality quality;

  /// From the `keyFallback` setting. When false, only the first key is tried.
  final bool keyFallback;

  /// The provider the user picked, if any. Tried first when its key is saved.
  final AiService? preferred;

  /// "Built in" was chosen: no service is called, even when a key is saved.
  final bool builtIn;
}

final class RemoteAgent {
  RemoteAgent({
    required this.vault,
    required this.transport,
    AnswerQuality quality = AnswerQuality.mid,
    bool keyFallback = true,
    AiService? preferred,
    Future<RemoteOptions> Function()? options,
  }) : _options =
           options ??
           (() async => RemoteOptions(
             quality: quality,
             keyFallback: keyFallback,
             preferred: preferred,
           ));

  final KeyVault vault;
  final AiTransport transport;

  /// Read at the start of every message.
  final Future<RemoteOptions> Function() _options;

  static const List<AiService> _defaultOrder = <AiService>[
    AiService.claude,
    AiService.openai,
    AiService.gemini,
  ];

  Future<RemoteOutcome<AiUnderstanding>> understand(
    AiRequest request, {
    AiCancelToken? cancel,
  }) async {
    final RemoteOptions o = await _options();
    return _run<AiUnderstanding>(
      o,
      cancel,
      (AiProvider provider, AiCancelToken? token) =>
          provider.understand(request, quality: o.quality, cancel: token),
    );
  }

  /// Reads a food or receipt photo. The bytes are scaled and stripped first.
  Future<RemoteOutcome<PhotoReading>> readPhoto(
    Uint8List rawImage,
    PhotoKind kind, {
    required DateTime today,
    String currency = 'Rs',
    AiCancelToken? cancel,
  }) async {
    final RemoteOptions o = await _options();
    if (o.builtIn) return _noKey<PhotoReading>();
    final PreparedPhoto photo;
    try {
      // Decoding and scaling a large photo is slow; keep it off the UI
      // isolate so the screen does not freeze.
      photo = await Isolate.run(() => preparePhoto(rawImage));
    } on AiError catch (e) {
      return RemoteUnavailable<PhotoReading>(
        RemoteUnavailableReason.failed,
        e.userMessage,
      );
    }
    return _run<PhotoReading>(
      o,
      cancel,
      (AiProvider provider, AiCancelToken? token) => provider.readPhoto(
        photo,
        kind,
        quality: o.quality,
        today: today,
        currency: currency,
        cancel: token,
      ),
    );
  }

  /// Saved services in the order they are tried. Empty for "Built in".
  Future<List<AiService>> order([RemoteOptions? options]) async {
    final RemoteOptions o = options ?? await _options();
    if (o.builtIn) return const <AiService>[];
    final Set<AiService> saved = await vault.saved();
    final List<AiService> out = <AiService>[];
    final AiService? first = o.preferred;
    if (first != null && saved.contains(first)) {
      out.add(first);
    }
    for (final AiService service in _defaultOrder) {
      if (saved.contains(service) && !out.contains(service)) {
        out.add(service);
      }
    }
    return out;
  }

  RemoteUnavailable<T> _noKey<T>() => RemoteUnavailable<T>(
    RemoteUnavailableReason.noKey,
    AiError(AiErrorKind.notConfigured).userMessage,
  );

  Future<RemoteOutcome<T>> _run<T>(
    RemoteOptions o,
    AiCancelToken? cancel,
    Future<T> Function(AiProvider provider, AiCancelToken? token) call,
  ) async {
    if (cancel?.isCancelled ?? false) {
      return RemoteCancelled<T>();
    }
    final List<AiService> services = await order(o);
    if (services.isEmpty) {
      return _noKey<T>();
    }

    AiError? last;
    AiService? lastService;
    int tried = 0;
    for (final AiService service in services) {
      final String? key = await vault.read(service);
      if (key == null || key.isEmpty) {
        continue;
      }
      tried++;
      try {
        final T value = await call(
          providerFor(service, key, transport),
          cancel,
        );
        return RemoteAnswered<T>(service, value);
      } on AiError catch (e) {
        if (e.kind == AiErrorKind.cancelled) {
          return RemoteCancelled<T>();
        }
        if (e.kind == AiErrorKind.refused) {
          return RemoteRefused<T>(service);
        }
        last = e;
        lastService = service;
        if (!(o.keyFallback && e.fallbackable)) {
          break;
        }
      }
    }

    if (last == null) {
      return _noKey<T>();
    }
    final RemoteUnavailableReason reason = switch (last.kind) {
      AiErrorKind.offline => RemoteUnavailableReason.offline,
      AiErrorKind.timeout => RemoteUnavailableReason.timeout,
      _ when last.fallbackable && tried > 1 =>
        RemoteUnavailableReason.allKeysFailed,
      _ => RemoteUnavailableReason.failed,
    };
    final String message = reason == RemoteUnavailableReason.allKeysFailed
        ? 'None of your saved keys worked. Using the built-in answers.'
        : last.userMessage;
    return RemoteUnavailable<T>(reason, message, service: lastService);
  }
}
