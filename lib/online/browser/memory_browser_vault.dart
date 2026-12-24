/// In memory vault for tests. Behaves like the IndexedDB one without a
/// browser: the same merge rules, the same epoch changes and the same
/// clearing.
library;

import 'dart:convert';

import '../core/api.dart';
import '../core/keeping.dart';
import 'browser_vault.dart';

final class MemoryBrowserVault extends BrowserVault {
  OnlineTokens? _tokens;
  int? _epoch;
  Object? _kdfJson;
  String? _wrapped;
  final Map<String, OnlinePullRow> _rows = <String, OnlinePullRow>{};
  int _cursor = 0;
  final Map<String, OnlinePushedRow> _waiting = <String, OnlinePushedRow>{};
  List<int>? _stayKey;
  PreparedCopy? _prepared;

  int get epoch => _epoch ?? 0;
  int get cursor => _cursor;
  int get rowCount => _rows.length;
  int get waitingCount => _waiting.length;

  /// Every stored string, for the test that no readable row is in the vault.
  Iterable<String> get storedText sync* {
    for (final OnlinePullRow row in _rows.values) {
      yield row.k;
      yield row.body;
    }
    for (final OnlinePushedRow row in _waiting.values) {
      yield row.k;
      yield row.body;
    }
    final String? wrapped = _wrapped;
    if (wrapped != null) yield wrapped;
    final Object? kdf = _kdfJson;
    if (kdf != null) yield jsonEncode(kdf);
    final List<int>? key = _stayKey;
    if (key != null) yield base64Url.encode(key);
    final PreparedCopy? prepared = _prepared;
    if (prepared != null) yield prepared.encode();
  }

  @override
  Future<OnlineTokens?> read() async => _tokens;

  @override
  Future<void> save(OnlineTokens tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;

  @override
  Future<VaultSnapshot> readSnapshot() async => VaultSnapshot(
    tokens: _tokens,
    epoch: _epoch,
    kdfJson: _kdfJson,
    wrapped: _wrapped,
    rows: _rows.values.toList(),
    cursor: _cursor,
    waiting: _waiting.values.toList(),
    hasStayKey: _stayKey != null,
    prepared: _prepared,
  );

  @override
  Future<void> saveCopyMeta({
    required int epoch,
    Object? kdfJson,
    String? wrapped,
  }) async {
    if (_epoch != null && _epoch != epoch) {
      _rows.clear();
      _waiting.clear();
      _cursor = 0;
      _stayKey = null;
      _kdfJson = null;
      _wrapped = null;
    }
    _epoch = epoch;
    if (kdfJson != null) _kdfJson = kdfJson;
    if (wrapped != null) _wrapped = wrapped;
  }

  @override
  Future<void> savePulled(
    int epoch,
    List<OnlinePullRow> rows,
    int cursor,
  ) async {
    if (_epoch != null && _epoch != epoch) {
      _rows.clear();
      _waiting.clear();
      _cursor = 0;
      _stayKey = null;
    }
    _epoch = epoch;
    for (final OnlinePullRow row in rows) {
      final OnlinePullRow? old = _rows[row.k];
      if (old == null || row.seq >= old.seq) _rows[row.k] = row;
    }
    _cursor = cursor;
  }

  @override
  Future<void> saveWaiting(int epoch, List<OnlinePushedRow> rows) async {
    if (_epoch != null && _epoch != epoch) {
      _rows.clear();
      _cursor = 0;
      _stayKey = null;
    }
    _epoch = epoch;
    _waiting
      ..clear()
      ..addEntries(rows.map((OnlinePushedRow row) => MapEntry(row.k, row)));
  }

  @override
  Future<void> saveStayKey(List<int> dataKey) async =>
      _stayKey = List<int>.from(dataKey);

  @override
  Future<List<int>?> readStayKey() async => _stayKey;

  @override
  Future<void> clearStayKey() async => _stayKey = null;

  @override
  Future<void> forgetCopy() async {
    _epoch = null;
    _kdfJson = null;
    _wrapped = null;
    _rows.clear();
    _waiting.clear();
    _cursor = 0;
    _stayKey = null;
    _prepared = null;
  }

  @override
  Future<void> clearAll() async {
    _tokens = null;
    await forgetCopy();
  }

  @override
  Future<void> savePrepared(PreparedCopy? copy) async => _prepared = copy;
}
