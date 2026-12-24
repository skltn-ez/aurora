/// The browser's IndexedDB vault.
///
/// One database, "aurora-online": the sign-in tokens, the epoch and cursor,
/// the locked rows keyed by k (highest seq wins), the waiting rows, and with
/// "Stay unlocked here" the data key locked by a non-extractable AES-GCM key
/// that SubtleCrypto made. Nothing readable is stored anywhere, and nothing
/// goes to localStorage.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../core/api.dart';
import '../core/keeping.dart';
import 'browser_vault.dart';

const String _dbName = 'aurora-online';
const String _kv = 'kv';
const String _rows = 'rows';
const String _waiting = 'waiting';

@JS()
@anonymous
extension type _JsAesGcm._(JSObject _) implements JSObject {
  external factory _JsAesGcm({String name, JSUint8Array iv});
}

@JS()
@anonymous
extension type _JsCryptoEntry._(JSObject _) implements JSObject {
  external factory _JsCryptoEntry({
    required web.CryptoKey key,
    required JSUint8Array iv,
    required JSUint8Array cipher,
  });

  external web.CryptoKey get key;
  external JSUint8Array get iv;
  external JSUint8Array get cipher;
}

@JS()
@anonymous
extension type _JsCipherEntry._(JSObject _) implements JSObject {
  external factory _JsCipherEntry({
    required JSUint8Array iv,
    required JSUint8Array cipher,
  });

  external JSUint8Array get iv;
  external JSUint8Array get cipher;
}

final class IndexedDbVault extends BrowserVault {
  Future<web.IDBDatabase>? _opening;
  String? _preparedInMemory;

  Future<web.IDBDatabase> _db() {
    final Future<web.IDBDatabase>? pending = _opening;
    if (pending != null) return pending;
    final Future<web.IDBDatabase> opening = _open().catchError((
      Object error,
      StackTrace stack,
    ) {
      _opening = null;
      throw error;
    });
    _opening = opening;
    return opening;
  }

  Future<web.IDBDatabase> _open() async {
    final web.IDBOpenDBRequest request = web.window.indexedDB.open(_dbName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final web.IDBDatabase db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_kv)) {
        db.createObjectStore(_kv);
      }
      if (!db.objectStoreNames.contains(_rows)) {
        db.createObjectStore(
          _rows,
          web.IDBObjectStoreParameters(keyPath: 'k'.toJS),
        );
      }
      if (!db.objectStoreNames.contains(_waiting)) {
        db.createObjectStore(
          _waiting,
          web.IDBObjectStoreParameters(keyPath: 'k'.toJS),
        );
      }
    }).toJS;
    final JSAny? result = await _request(request);
    return result as web.IDBDatabase;
  }

  Future<JSAny?> _request(web.IDBRequest request) {
    final Completer<JSAny?> completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) {
      if (!completer.isCompleted) completer.complete(request.result);
    }).toJS;
    request.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('The vault could not be read'));
      }
    }).toJS;
    return completer.future;
  }

  Future<void> _done(web.IDBTransaction tx) {
    final Completer<void> completer = Completer<void>();
    tx.oncomplete = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    tx.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('The vault could not be written'));
      }
    }).toJS;
    tx.onabort = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('The vault transaction stopped'));
      }
    }).toJS;
    return completer.future;
  }

  web.IDBTransaction _transaction(
    web.IDBDatabase db,
    List<String> stores,
    String mode,
  ) {
    return db.transaction(
      <JSString>[for (final String store in stores) store.toJS].toJS,
      mode,
    );
  }

  static Map<String, Object?> _tokensMap(OnlineTokens tokens) =>
      <String, Object?>{
        'accessToken': tokens.accessToken,
        'refreshToken': tokens.refreshToken,
        'expiresAt': tokens.expiresAt.millisecondsSinceEpoch,
        'userId': tokens.userId,
        'email': tokens.email,
      };

  static OnlineTokens? _tokensOf(JSAny? value) {
    if (value == null || value.isUndefinedOrNull) return null;
    final Map<Object?, Object?> map =
        (value.dartify()! as Map<Object?, Object?>);
    return OnlineTokens(
      accessToken: map['accessToken']! as String,
      refreshToken: map['refreshToken']! as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (map['expiresAt']! as num).toInt(),
        isUtc: true,
      ),
      userId: map['userId']! as String,
      email: map['email'] as String?,
    );
  }

  static Map<Object?, Object?>? _mapOf(JSAny? value) {
    if (value == null || value.isUndefinedOrNull) return null;
    return value.dartify()! as Map<Object?, Object?>;
  }

  static OnlinePullRow _pullRowOf(Map<Object?, Object?> map) => OnlinePullRow(
    k: map['k']! as String,
    stamp: (map['stamp']! as num).toInt(),
    seq: (map['seq']! as num).toInt(),
    body: map['body']! as String,
  );

  static OnlinePushedRow _pushedRowOf(Map<Object?, Object?> map) =>
      OnlinePushedRow(
        k: map['k']! as String,
        stamp: (map['stamp']! as num).toInt(),
        body: map['body']! as String,
      );

  static JSObject _pullRowJs(OnlinePullRow row) =>
      <String, Object?>{
            'k': row.k,
            'stamp': row.stamp,
            'seq': row.seq,
            'body': row.body,
          }.jsify()!
          as JSObject;

  static JSObject _pushedRowJs(OnlinePushedRow row) =>
      <String, Object?>{
            'k': row.k,
            'stamp': row.stamp,
            'body': row.body,
          }.jsify()!
          as JSObject;

  @override
  Future<OnlineTokens?> read() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readonly');
    final Future<void> done = _done(tx);
    final JSAny? value = await _request(tx.objectStore(_kv).get('tokens'.toJS));
    await done;
    return _tokensOf(value);
  }

  @override
  Future<void> save(OnlineTokens tokens) async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readwrite');
    final Future<void> done = _done(tx);
    tx.objectStore(_kv).put(_tokensMap(tokens).jsify(), 'tokens'.toJS);
    await done;
  }

  @override
  Future<void> clear() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readwrite');
    final Future<void> done = _done(tx);
    tx.objectStore(_kv).delete('tokens'.toJS);
    await done;
  }

  @override
  Future<VaultSnapshot> readSnapshot() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readonly');
    final Future<void> done = _done(tx);
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    final Future<JSAny?> tokens = _request(kv.get('tokens'.toJS));
    final Future<JSAny?> meta = _request(kv.get('meta'.toJS));
    final Future<JSAny?> stay = _request(kv.get('stay'.toJS));
    final Future<JSAny?> prepared = _request(kv.get('prepared'.toJS));
    final Future<JSAny?> rows = _request(tx.objectStore(_rows).getAll());
    final Future<JSAny?> waiting = _request(tx.objectStore(_waiting).getAll());

    final List<JSAny?> values = await Future.wait<JSAny?>(<Future<JSAny?>>[
      tokens,
      meta,
      stay,
      prepared,
      rows,
      waiting,
    ]);
    final JSAny? tokensValue = values[0];
    final JSAny? metaValue = values[1];
    final JSAny? stayValue = values[2];
    final JSAny? preparedValue = values[3];
    final JSAny? rowsValue = values[4];
    final JSAny? waitingValue = values[5];

    final Map<Object?, Object?>? metaMap = _mapOf(metaValue);
    final int? epoch = metaMap == null
        ? null
        : (metaMap['epoch'] as num?)?.toInt();
    final int cursor = metaMap == null
        ? 0
        : (metaMap['cursor'] as num?)?.toInt() ?? 0;
    Object? kdfJson;
    final Object? rawKdf = metaMap?['kdf'];
    if (rawKdf is String && rawKdf.isNotEmpty) {
      try {
        kdfJson = jsonDecode(rawKdf);
      } catch (_) {
        kdfJson = null;
      }
    }
    final String? wrapped = metaMap?['wrapped'] as String?;

    final List<OnlinePullRow> pulled = <OnlinePullRow>[];
    if (rowsValue != null && !rowsValue.isUndefinedOrNull) {
      final List<Object?> list = (rowsValue.dartify()! as List<Object?>);
      for (final Object? item in list) {
        if (item is Map<Object?, Object?>) pulled.add(_pullRowOf(item));
      }
    }
    final List<OnlinePushedRow> pushed = <OnlinePushedRow>[];
    if (waitingValue != null && !waitingValue.isUndefinedOrNull) {
      final List<Object?> list = (waitingValue.dartify()! as List<Object?>);
      for (final Object? item in list) {
        if (item is Map<Object?, Object?>) pushed.add(_pushedRowOf(item));
      }
    }

    PreparedCopy? preparedCopy;
    if (preparedValue != null &&
        !preparedValue.isUndefinedOrNull &&
        stayValue != null &&
        !stayValue.isUndefinedOrNull) {
      try {
        final _JsCryptoEntry stayEntry = _JsCryptoEntry._(
          stayValue as JSObject,
        );
        final _JsCipherEntry entry = _JsCipherEntry._(
          preparedValue as JSObject,
        );
        final String text = await _decryptText(stayEntry.key, entry);
        preparedCopy = PreparedCopy.decode(text);
      } catch (_) {
        preparedCopy = null;
      }
    }
    preparedCopy ??= PreparedCopy.decode(_preparedInMemory);

    await done;
    return VaultSnapshot(
      tokens: _tokensOf(tokensValue),
      epoch: epoch,
      kdfJson: kdfJson,
      wrapped: wrapped,
      rows: pulled,
      cursor: cursor,
      waiting: pushed,
      hasStayKey: stayValue != null && !stayValue.isUndefinedOrNull,
      prepared: preparedCopy,
    );
  }

  @override
  Future<void> saveCopyMeta({
    required int epoch,
    Object? kdfJson,
    String? wrapped,
  }) async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readwrite');
    final Future<void> done = _done(tx);
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    final Map<Object?, Object?>? old = _mapOf(
      await _request(kv.get('meta'.toJS)),
    );
    final bool changed =
        old != null && (old['epoch'] as num?)?.toInt() != epoch;
    if (changed) {
      tx.objectStore(_rows).clear();
      tx.objectStore(_waiting).clear();
      kv.delete('stay'.toJS);
      kv.delete('prepared'.toJS);
    }
    final Object? existingKdf = changed ? null : old?['kdf'];
    final Object? existingWrapped = changed ? null : old?['wrapped'];
    kv.put(
      <String, Object?>{
        'epoch': epoch,
        'cursor': old != null && !changed ? old['cursor'] : 0,
        'kdf': kdfJson != null ? jsonEncode(kdfJson) : (existingKdf ?? ''),
        'wrapped': wrapped ?? (existingWrapped ?? ''),
      }.jsify(),
      'meta'.toJS,
    );
    await done;
  }

  @override
  Future<void> savePulled(
    int epoch,
    List<OnlinePullRow> rows,
    int cursor,
  ) async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readwrite');
    final Future<void> done = _done(tx);
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    final web.IDBObjectStore rowStore = tx.objectStore(_rows);
    final Map<Object?, Object?>? old = _mapOf(
      await _request(kv.get('meta'.toJS)),
    );
    final int? oldEpoch = old == null ? null : (old['epoch'] as num?)?.toInt();
    if (oldEpoch != null && oldEpoch != epoch) {
      rowStore.clear();
      tx.objectStore(_waiting).clear();
      kv.delete('stay'.toJS);
      kv.delete('prepared'.toJS);
    }
    for (final OnlinePullRow row in rows) {
      final Map<Object?, Object?>? existing = _mapOf(
        await _request(rowStore.get(row.k.toJS)),
      );
      final int? oldSeq = existing == null
          ? null
          : (existing['seq'] as num?)?.toInt();
      if (oldSeq == null || row.seq >= oldSeq) {
        rowStore.put(_pullRowJs(row));
      }
    }
    kv.put(
      <String, Object?>{
        'epoch': epoch,
        'cursor': cursor,
        'kdf': old?['kdf'] ?? '',
        'wrapped': old?['wrapped'] ?? '',
      }.jsify(),
      'meta'.toJS,
    );
    await done;
  }

  @override
  Future<void> saveWaiting(int epoch, List<OnlinePushedRow> rows) async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readwrite');
    final Future<void> done = _done(tx);
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    final Map<Object?, Object?>? old = _mapOf(
      await _request(kv.get('meta'.toJS)),
    );
    final int? oldEpoch = old == null ? null : (old['epoch'] as num?)?.toInt();
    if (oldEpoch != null && oldEpoch != epoch) {
      tx.objectStore(_rows).clear();
      kv.delete('stay'.toJS);
      kv.delete('prepared'.toJS);
    }
    final web.IDBObjectStore waiting = tx.objectStore(_waiting);
    waiting.clear();
    for (final OnlinePushedRow row in rows) {
      waiting.put(_pushedRowJs(row));
    }
    kv.put(
      <String, Object?>{
        'epoch': epoch,
        'cursor': oldEpoch == epoch ? (old?['cursor'] ?? 0) : 0,
        'kdf': old?['kdf'] ?? '',
        'wrapped': old?['wrapped'] ?? '',
      }.jsify(),
      'meta'.toJS,
    );
    await done;
  }

  Future<web.CryptoKey> _cryptoKey() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction readTx = _transaction(db, <String>[
      _kv,
    ], 'readonly');
    final Future<void> readDone = _done(readTx);
    final JSAny? existing = await _request(
      readTx.objectStore(_kv).get('stayCrypto'.toJS),
    );
    await readDone;
    if (existing != null && !existing.isUndefinedOrNull) {
      return existing as web.CryptoKey;
    }
    final JSAny? generated = await web.window.crypto.subtle
        .generateKey(
          <String, Object?>{'name': 'AES-GCM', 'length': 256}.jsify()!,
          false,
          <JSString>['encrypt'.toJS, 'decrypt'.toJS].toJS,
        )
        .toDart;
    final web.CryptoKey key = generated! as web.CryptoKey;
    final web.IDBTransaction writeTx = _transaction(db, <String>[
      _kv,
    ], 'readwrite');
    final Future<void> writeDone = _done(writeTx);
    writeTx.objectStore(_kv).put(key, 'stayCrypto'.toJS);
    await writeDone;
    return key;
  }

  Future<_JsCipherEntry> _encrypt(web.CryptoKey key, List<int> clear) async {
    final JSUint8Array iv =
        web.window.crypto.getRandomValues(Uint8List(12).toJS) as JSUint8Array;
    final JSAny? out = await web.window.crypto.subtle
        .encrypt(
          _JsAesGcm(name: 'AES-GCM', iv: iv),
          key,
          Uint8List.fromList(clear).toJS,
        )
        .toDart;
    final JSArrayBuffer buffer = out! as JSArrayBuffer;
    final JSUint8Array cipher = JSUint8Array(buffer);
    return _JsCipherEntry(iv: iv, cipher: cipher);
  }

  Future<List<int>> _decrypt(web.CryptoKey key, _JsCipherEntry entry) async {
    final JSAny? out = await web.window.crypto.subtle
        .decrypt(_JsAesGcm(name: 'AES-GCM', iv: entry.iv), key, entry.cipher)
        .toDart;
    final JSArrayBuffer buffer = out! as JSArrayBuffer;
    return JSUint8Array(buffer).toDart;
  }

  Future<String> _decryptText(web.CryptoKey key, _JsCipherEntry entry) async {
    final List<int> clear = await _decrypt(key, entry);
    return utf8.decode(clear);
  }

  @override
  Future<void> saveStayKey(List<int> dataKey) async {
    final web.CryptoKey key = await _cryptoKey();
    final _JsCipherEntry entry = await _encrypt(key, dataKey);
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readwrite');
    final Future<void> done = _done(tx);
    tx
        .objectStore(_kv)
        .put(
          _JsCryptoEntry(key: key, iv: entry.iv, cipher: entry.cipher),
          'stay'.toJS,
        );
    await done;
  }

  @override
  Future<List<int>?> readStayKey() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readonly');
    final Future<void> done = _done(tx);
    final JSAny? value = await _request(tx.objectStore(_kv).get('stay'.toJS));
    await done;
    if (value == null || value.isUndefinedOrNull) return null;
    try {
      final _JsCryptoEntry entry = _JsCryptoEntry._(value as JSObject);
      return await _decrypt(
        entry.key,
        _JsCipherEntry(iv: entry.iv, cipher: entry.cipher),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearStayKey() async {
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readwrite');
    final Future<void> done = _done(tx);
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    kv.delete('stay'.toJS);
    kv.delete('prepared'.toJS);
    kv.delete('stayCrypto'.toJS);
    await done;
  }

  @override
  Future<void> savePrepared(PreparedCopy? copy) async {
    _preparedInMemory = copy?.encode();
    if (copy == null) {
      final web.IDBDatabase db = await _db();
      final web.IDBTransaction tx = _transaction(db, <String>[
        _kv,
      ], 'readwrite');
      final Future<void> done = _done(tx);
      tx.objectStore(_kv).delete('prepared'.toJS);
      await done;
      return;
    }
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction readTx = _transaction(db, <String>[
      _kv,
    ], 'readonly');
    final Future<void> readDone = _done(readTx);
    final JSAny? stay = await _request(
      readTx.objectStore(_kv).get('stay'.toJS),
    );
    await readDone;
    if (stay == null || stay.isUndefinedOrNull) return;
    final _JsCryptoEntry entry = _JsCryptoEntry._(stay as JSObject);
    final _JsCipherEntry cipher = await _encrypt(
      entry.key,
      utf8.encode(copy.encode()),
    );
    final web.IDBTransaction tx = _transaction(db, <String>[_kv], 'readwrite');
    final Future<void> done = _done(tx);
    tx
        .objectStore(_kv)
        .put(
          _JsCipherEntry(iv: cipher.iv, cipher: cipher.cipher),
          'prepared'.toJS,
        );
    await done;
  }

  @override
  Future<void> forgetCopy() async {
    _preparedInMemory = null;
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readwrite');
    final Future<void> done = _done(tx);
    tx.objectStore(_rows).clear();
    tx.objectStore(_waiting).clear();
    final web.IDBObjectStore kv = tx.objectStore(_kv);
    for (final String key in <String>[
      'meta',
      'stay',
      'stayCrypto',
      'prepared',
    ]) {
      kv.delete(key.toJS);
    }
    await done;
  }

  @override
  Future<void> clearAll() async {
    _preparedInMemory = null;
    final web.IDBDatabase db = await _db();
    final web.IDBTransaction tx = _transaction(db, <String>[
      _kv,
      _rows,
      _waiting,
    ], 'readwrite');
    final Future<void> done = _done(tx);
    tx.objectStore(_kv).clear();
    tx.objectStore(_rows).clear();
    tx.objectStore(_waiting).clear();
    await done;
  }
}
