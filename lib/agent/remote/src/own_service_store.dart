/// Secure storage for user-supplied OpenAI-compatible services.
///
/// All saved services and their keys live together in ONE JSON value under
/// [storageKey] in [SecretStore], so a key can never be separated from its
/// address. Nothing is written to the database.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:aurora/agent/remote/src/key_vault.dart';
import 'package:aurora/agent/remote/src/own_address.dart';
import 'package:aurora/agent/remote/src/own_service.dart';

/// Handle returned by [OwnServiceStore.remove] so Undo can put the service
/// back. Never exposes the key or address.
final class RemovedOwnService {
  RemovedOwnService._(this._store, this._service, this._index);

  final OwnServiceStore _store;
  final OwnService? _service;
  final int _index;
  bool _restored = false;
  Future<bool>? _pending;

  bool get removed => _service != null;

  /// Restores the removed service once. Safe to call more than once.
  Future<bool> restore() {
    final OwnService? service = _service;
    if (service == null || _restored) {
      return Future<bool>.value(false);
    }
    final Future<bool>? pending = _pending;
    if (pending != null) return pending;
    final Future<bool> result = () async {
      try {
        await _store._restoreAt(service, _index);
        _restored = true;
        return true;
      } finally {
        _pending = null;
      }
    }();
    _pending = result;
    return result;
  }

  @override
  String toString() => 'RemovedOwnService(removed: $removed)';
}

/// Manages [OwnService] entries in [SecretStore].
final class OwnServiceStore {
  OwnServiceStore(this.store, {Random? random})
    : _random = random ?? Random.secure();

  static const String storageKey = 'aurora.own.services';
  static final RegExp _validKeyPattern = RegExp(r'^[\x21-\x7E]+$');

  final SecretStore store;
  final Random _random;
  final StreamController<List<OwnServiceView>> _changes =
      StreamController<List<OwnServiceView>>.broadcast();
  Future<void> _queue = Future<void>.value();

  /// Runs write operations one after another so two overlapping calls cannot
  /// read the same old list and lose one of the changes.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final Completer<void> gate = Completer<void>();
    final Future<void> previous = _queue;
    _queue = gate.future;
    return () async {
      await previous;
      try {
        return await action();
      } finally {
        gate.complete();
      }
    }();
  }

  /// Reads all saved services. A missing or broken JSON value returns an
  /// empty list and never throws.
  Future<List<OwnService>> loadAll() => _loadAll(throwOnReadError: false);

  Future<List<OwnService>> _loadAll({required bool throwOnReadError}) async {
    final String? raw;
    try {
      raw = await store.read(storageKey);
    } catch (_) {
      if (throwOnReadError) rethrow;
      return const <OwnService>[];
    }
    if (raw == null || raw.trim().isEmpty) {
      return const <OwnService>[];
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const <OwnService>[];
    }
    final List<Object?>? entries = switch (decoded) {
      Map<String, Object?> m when m['services'] is List<Object?> =>
        m['services']! as List<Object?>,
      List<Object?> l => l,
      _ => null,
    };
    if (entries == null) return const <OwnService>[];

    final List<OwnService> out = <OwnService>[];
    final Set<String> seenIds = <String>{};
    final Set<String> seenUrls = <String>{};
    for (final Object? entry in entries) {
      final OwnService? parsed = _decodeEntry(entry);
      if (parsed == null) continue;
      if (!seenIds.add(parsed.id) || !seenUrls.add(parsed.url)) continue;
      out.add(parsed);
    }
    return List<OwnService>.unmodifiable(out);
  }

  OwnService? _decodeEntry(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final Object? id = raw['id'];
    final Object? urlRaw = raw['url'];
    if (id is! String ||
        !id.startsWith('own_') ||
        id.length <= 4 ||
        urlRaw is! String) {
      return null;
    }
    final OwnAddressResult addr = parseOwnAddress(urlRaw);
    if (addr is! OwnAddressValid) return null;

    final Object? keyRaw = raw['key'];
    final String key = keyRaw is String ? keyRaw.trim() : '';
    if (key.isNotEmpty && !_validKeyPattern.hasMatch(key)) return null;

    final Object? nameRaw = raw['name'];
    final String name = (nameRaw is String && nameRaw.trim().isNotEmpty)
        ? nameRaw.trim()
        : addr.name;

    final List<OwnModel> found = <OwnModel>[];
    final Object? foundRaw = raw['found'];
    if (foundRaw is List<Object?>) {
      for (final Object? item in foundRaw) {
        final OwnModel? model = OwnModel.fromJson(item);
        if (model != null) found.add(model);
      }
    }

    return OwnService(
      id: id,
      name: name,
      url: addr.url,
      key: key,
      found: List<OwnModel>.unmodifiable(found),
      ai: _optStr(raw['ai']),
      see: _optStr(raw['see']),
      hear: _optStr(raw['hear']),
      say: _optStr(raw['say']),
      sound: _optStr(raw['sound']),
    );
  }

  static String? _optStr(Object? raw) {
    if (raw is! String) return null;
    final String trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<OwnService?> findById(String id) async {
    final List<OwnService> all = await loadAll();
    for (final OwnService s in all) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<List<OwnServiceView>> list() async {
    final List<OwnService> all = await loadAll();
    return List<OwnServiceView>.unmodifiable(
      all.map((OwnService s) => s.toView()),
    );
  }

  Stream<List<OwnServiceView>> watch() => _changes.stream;

  /// Resolves the effective API key for a candidate [url] and [rawKey],
  /// enforcing that a changed scheme, host, or port requires its key to be
  /// entered again.
  Future<({OwnTestStatus? error, String key})> resolveKey({
    required String normalizedUrl,
    String? rawKey,
    String? existingId,
    bool clearKey = false,
  }) async {
    final String typed = (rawKey ?? '').trim();
    if (typed.isNotEmpty) {
      if (!_validKeyPattern.hasMatch(typed)) {
        return (error: OwnTestStatus.badKey, key: '');
      }
      return (error: null, key: typed);
    }
    if (clearKey) {
      return (error: null, key: '');
    }
    final List<OwnService> all = await loadAll();
    return _resolveFromSaved(
      all: all,
      normalizedUrl: normalizedUrl,
      existingId: existingId,
    );
  }

  ({OwnTestStatus? error, String key}) _resolveFromSaved({
    required List<OwnService> all,
    required String normalizedUrl,
    String? existingId,
  }) {
    OwnService? existing;
    if (existingId != null) {
      for (final OwnService s in all) {
        if (s.id == existingId) {
          existing = s;
          break;
        }
      }
    }
    if (existing != null) {
      if (existing.key.isNotEmpty) {
        if (!sameOwnUrlOrigin(existing.url, normalizedUrl)) {
          return (error: OwnTestStatus.needsKey, key: '');
        }
        return (error: null, key: existing.key);
      }
      return (error: null, key: '');
    }

    // New save matching an already-saved normalized URL: reuse its key only
    // because the normalized URL (and therefore origin) is identical.
    for (final OwnService s in all) {
      if (s.url == normalizedUrl) {
        return (error: null, key: s.key);
      }
    }
    return (error: null, key: '');
  }

  /// Saves or updates a service. Saving a URL that is already saved updates
  /// that entry instead of creating a duplicate.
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
  }) async {
    final OwnAddressResult addr = parseOwnAddress(url);
    if (addr is OwnAddressInvalid) {
      return OwnSaveFailure(
        addr.problem == OwnAddressProblem.notHttps
            ? OwnTestStatus.notHttps
            : OwnTestStatus.badAddress,
      );
    }
    final OwnAddressValid valid = addr as OwnAddressValid;
    final String typedKey = (key ?? '').trim();
    if (typedKey.isNotEmpty && !_validKeyPattern.hasMatch(typedKey)) {
      return const OwnSaveFailure(OwnTestStatus.badKey);
    }

    return _serialized<OwnSaveResult>(() async {
      final List<OwnService> current = List<OwnService>.of(
        await _loadAll(throwOnReadError: true),
      );
      final ({OwnTestStatus? error, String key}) resolvedKey;
      if (typedKey.isNotEmpty) {
        resolvedKey = (error: null, key: typedKey);
      } else if (clearKey) {
        resolvedKey = (error: null, key: '');
      } else {
        resolvedKey = _resolveFromSaved(
          all: current,
          normalizedUrl: valid.url,
          existingId: id,
        );
      }
      if (resolvedKey.error != null) {
        return OwnSaveFailure(resolvedKey.error!);
      }

      int matchIndex = -1;
      if (id != null) {
        matchIndex = current.indexWhere((OwnService s) => s.id == id);
      }
      final int urlIndex = current.indexWhere(
        (OwnService s) => s.url == valid.url,
      );
      if (matchIndex < 0) {
        matchIndex = urlIndex;
      } else if (urlIndex >= 0 && urlIndex != matchIndex) {
        // Editing one entry to another already-saved URL merges into the
        // target without leaving duplicate URLs.
        current.removeAt(matchIndex);
        matchIndex = current.indexWhere((OwnService s) => s.url == valid.url);
      }

      final OwnService? was = matchIndex >= 0 ? current[matchIndex] : null;
      final String finalId =
          was?.id ?? _newId(current.map((OwnService s) => s.id).toSet());
      final String finalName = (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : valid.name;

      final OwnService saved = OwnService(
        id: finalId,
        name: finalName,
        url: valid.url,
        key: resolvedKey.key,
        found: List<OwnModel>.unmodifiable(found ?? was?.found ?? const []),
        ai: updateAi ? _cleanChoice(ai) : was?.ai,
        see: updateAi ? _cleanChoice(see) : was?.see,
        hear: updateVoice ? _cleanChoice(hear) : was?.hear,
        say: updateVoice ? _cleanChoice(say) : was?.say,
        sound: updateVoice ? _cleanChoice(sound) : was?.sound,
      );

      if (matchIndex >= 0) {
        current[matchIndex] = saved;
      } else {
        current.add(saved);
      }
      await _writeAll(current);
      return OwnSaveSuccess(saved.toView());
    });
  }

  static String? _cleanChoice(String? value) {
    if (value == null) return null;
    final String t = value.trim();
    return t.isEmpty ? null : t;
  }

  /// Removes the service with [id] and returns an undo handle whose [restore]
  /// puts it back.
  Future<RemovedOwnService> remove(String id) => _serialized(() async {
    final List<OwnService> current = List<OwnService>.of(
      await _loadAll(throwOnReadError: true),
    );
    final int index = current.indexWhere((OwnService s) => s.id == id);
    if (index < 0) {
      return RemovedOwnService._(this, null, -1);
    }
    final OwnService removed = current.removeAt(index);
    await _writeAll(current);
    return RemovedOwnService._(this, removed, index);
  });

  Future<void> _restoreAt(OwnService service, int index) =>
      _serialized(() async {
        final List<OwnService> current = List<OwnService>.of(
          await _loadAll(throwOnReadError: true),
        );
        if (current.any((OwnService s) => s.id == service.id)) return;
        final int existingUrl = current.indexWhere(
          (OwnService s) => s.url == service.url,
        );
        if (existingUrl >= 0) return;
        final int insertAt = index.clamp(0, current.length);
        current.insert(insertAt, service);
        await _writeAll(current);
      });

  /// Removes all saved services from secure storage ("Delete everything").
  Future<void> clear() => _serialized(() async {
    await store.delete(storageKey);
    _emit(const <OwnServiceView>[]);
  });

  Future<void> _writeAll(List<OwnService> services) async {
    final String encoded = jsonEncode(<String, Object?>{
      'v': 1,
      'services': services
          .map((OwnService s) => s.toJson())
          .toList(growable: false),
    });
    await store.write(storageKey, encoded);
    _emit(
      List<OwnServiceView>.unmodifiable(
        services.map((OwnService s) => s.toView()),
      ),
    );
  }

  void _emit(List<OwnServiceView> views) {
    if (!_changes.isClosed) {
      _changes.add(views);
    }
  }

  String _newId(Set<String> existing) {
    const String chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    for (int attempt = 0; attempt < 32; attempt++) {
      final StringBuffer buf = StringBuffer('own_');
      for (int i = 0; i < 12; i++) {
        buf.write(chars[_random.nextInt(chars.length)]);
      }
      final String id = buf.toString();
      if (!existing.contains(id)) return id;
    }
    return 'own_${DateTime.now().microsecondsSinceEpoch}';
  }

  void dispose() {
    unawaited(_changes.close());
  }
}
