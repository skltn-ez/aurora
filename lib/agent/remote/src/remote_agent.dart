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
import 'package:aurora/agent/remote/src/own_ai_provider.dart';
import 'package:aurora/agent/remote/src/own_service.dart';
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

final class RemoteAgent {
  RemoteAgent({
    required this.vault,
    required this.transport,
    AnswerQuality quality = AnswerQuality.mid,
    bool keyFallback = true,
    AiService? preferred,
    String? ownServiceId,
    Future<RemoteOptions> Function()? options,
  }) : _options =
           options ??
           (() async => RemoteOptions(
             quality: quality,
             keyFallback: keyFallback,
             preferred: preferred,
             ownServiceId: ownServiceId,
           ));

  final KeyVault vault;
  final AiTransport transport;

  /// Read at the start of every message.
  final Future<RemoteOptions> Function() _options;

  final Map<String, ({String sig, OwnAiProvider provider})> _ownProviders =
      <String, ({String sig, OwnAiProvider provider})>{};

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
    final List<AiService> candidates = await order(o, true);
    if (candidates.isEmpty) return _noKey<PhotoReading>();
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
      forPhoto: true,
    );
  }

  /// Saved services in the order they are tried. Empty for "Built in" or an
  /// own service id that no longer exists.
  Future<List<AiService>> order([
    RemoteOptions? options,
    bool photo = false,
  ]) async {
    final RemoteOptions o = options ?? await _options();
    if (o.builtIn) return const <AiService>[];

    final bool keyedPreferred =
        o.preferred != null && o.preferred != AiService.own;
    final bool wantsOwn =
        !keyedPreferred &&
        (o.preferred == AiService.own || o.ownServiceId != null);
    if (wantsOwn) {
      final String? id = o.ownServiceId;
      if (id == null || id.isEmpty) return const <AiService>[];
      final OwnService? own = await vault.ownServices.findById(id);
      if (own == null) return const <AiService>[];

      final List<AiService> out = <AiService>[];
      if (photo) {
        final bool canSee = own.see != null && own.see!.isNotEmpty;
        if (canSee) {
          out.add(AiService.own);
        } else if (!o.keyFallback) {
          return const <AiService>[];
        }
      } else {
        if (own.ai == null || own.ai!.isEmpty) return const <AiService>[];
        out.add(AiService.own);
      }

      if (o.keyFallback) {
        final Set<AiService> saved = await vault.saved();
        for (final AiService service in _defaultOrder) {
          if (saved.contains(service)) out.add(service);
        }
      }
      return out;
    }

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

  OwnAiProvider _ownProviderFor(OwnService own) {
    final String sig =
        '${own.url}\x00${own.key}\x00${own.ai ?? ''}\x00${own.see ?? ''}';
    final cached = _ownProviders[own.id];
    if (cached != null && cached.sig == sig) {
      return cached.provider;
    }
    final OwnAiProvider created = OwnAiProvider(
      serviceConfig: own,
      transport: transport,
    );
    _ownProviders[own.id] = (sig: sig, provider: created);
    return created;
  }

  RemoteUnavailable<T> _noKey<T>() => RemoteUnavailable<T>(
    RemoteUnavailableReason.noKey,
    AiError(AiErrorKind.notConfigured).userMessage,
  );

  Future<RemoteOutcome<T>> _run<T>(
    RemoteOptions o,
    AiCancelToken? cancel,
    Future<T> Function(AiProvider provider, AiCancelToken? token) call, {
    bool forPhoto = false,
  }) async {
    if (cancel?.isCancelled ?? false) {
      return RemoteCancelled<T>();
    }
    final List<AiService> services = await order(o, forPhoto);
    if (services.isEmpty) {
      return _noKey<T>();
    }

    AiError? last;
    AiService? lastService;
    int tried = 0;
    for (final AiService service in services) {
      final AiProvider provider;
      if (service == AiService.own) {
        final String? id = o.ownServiceId;
        final OwnService? own = id == null
            ? null
            : await vault.ownServices.findById(id);
        if (own == null) continue;
        provider = _ownProviderFor(own);
      } else {
        final String? key = await vault.read(service);
        if (key == null || key.isEmpty) {
          continue;
        }
        provider = providerFor(service, key, transport);
      }
      tried++;
      try {
        final T value = await call(provider, cancel);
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
    return RemoteUnavailable<T>(
      reason,
      message,
      service: lastService,
      keyRefused:
          last.kind == AiErrorKind.badKey ||
          last.kind == AiErrorKind.accessBlocked,
    );
  }
}
