/// Aurora online: keys and the locked form of one row.
///
/// Everything here is on `package:cryptography` so the phone and the browser
/// get the same bytes. PBKDF2 sits behind [Kdf] so a phone can swap in a
/// native implementation later. The format is fixed by `docs/ONLINE.md`;
/// `test/online/core/crypto_test.dart` pins it with vectors made outside
/// this code (Python's hashlib and cryptography).
library;

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' show sha256;

import '../online_ports.dart' show OnlineException, OnlineProblem;

/// Version of the JSON row text, the same as the database schema version.
const int kOnlineSchemaVersion = 6;

/// The only KDF this format allows.
const String kOnlineKdfAlg = 'pbkdf2-sha256';
const int kOnlineKdfVersion = 1;
const int kOnlineKdfDefaultRounds = 1000000;
const int kOnlineKdfMinRounds = 600000;
const int kOnlineKdfMaxRounds = 10000000;
const int kOnlineSaltLength = 16;
const int kOnlineKeyLength = 32;
const int kOnlineNonceLength = 12;
const int kOnlinePadTo = 256;

/// Refusal to use a key format. [reason] is one fixed word, never data.
final class OnlineKeyException implements Exception {
  const OnlineKeyException(this.reason);

  final String reason;

  @override
  String toString() => 'OnlineKeyException($reason)';
}

/// PBKDF2 with HMAC-SHA256, behind an interface so the phone can use a
/// platform implementation without touching the encryption format.
abstract interface class Kdf {
  Future<List<int>> deriveKey({
    required List<int> passphrase,
    required List<int> salt,
    required int rounds,
  });
}

/// The Dart PBKDF2 the browser and tests use.
final class Pbkdf2Kdf implements Kdf {
  const Pbkdf2Kdf();

  @override
  Future<List<int>> deriveKey({
    required List<int> passphrase,
    required List<int> salt,
    required int rounds,
  }) async {
    final algorithm = Pbkdf2.hmacSha256(
      iterations: rounds,
      bits: kOnlineKeyLength * 8,
    );
    final derived = await algorithm.deriveKey(
      secretKey: SecretKey(passphrase),
      nonce: salt,
    );
    return derived.extractBytes();
  }
}

/// Base64url without padding, the form the server stores.
String b64url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// Decode base64url with or without padding; null when it is not base64url.
List<int>? tryB64url(String text) {
  final unpadded = text.replaceAll('=', '');
  if (unpadded.length % 4 == 1) return null;
  try {
    return base64Url.decode(
      unpadded.padRight((unpadded.length + 3) ~/ 4 * 4, '='),
    );
  } catch (_) {
    return null;
  }
}

/// Hex SHA-256 of some text, used as the "sent" fingerprint of a row.
String hashText(String text) => sha256.convert(utf8.encode(text)).toString();

/// 12 random bytes from a secure source. Tests can pass fixed bytes.
typedef NonceSource = List<int> Function(int length);

List<int> secureNonce(int length) {
  final random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}

/// Fresh random bytes for a salt or a data key.
List<int> secureBytes(int length) => secureNonce(length);

/// The key derivation settings stored with the copy.
final class KdfInfo {
  const KdfInfo({required this.rounds, required this.salt});

  final int rounds;
  final List<int> salt;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': kOnlineKdfVersion,
    'alg': kOnlineKdfAlg,
    'rounds': rounds,
    'salt': b64url(salt),
  };

  /// Parse and check the KDF a copy says it uses. Refuses another algorithm,
  /// a salt that is not 16 bytes, and a round count out of range.
  static KdfInfo parse(Object? json) {
    if (json is! Map) throw const OnlineKeyException('badKdf');
    final map = json;
    if (map['v'] != kOnlineKdfVersion) {
      throw const OnlineKeyException('badKdf');
    }
    if (map['alg'] != kOnlineKdfAlg) {
      throw const OnlineKeyException('badKdf');
    }
    final rounds = map['rounds'];
    if (rounds is! int ||
        rounds < kOnlineKdfMinRounds ||
        rounds > kOnlineKdfMaxRounds) {
      throw const OnlineKeyException('badKdf');
    }
    final saltText = map['salt'];
    if (saltText is! String) throw const OnlineKeyException('badKdf');
    final salt = tryB64url(saltText);
    if (salt == null || salt.length != kOnlineSaltLength) {
      throw const OnlineKeyException('badKdf');
    }
    return KdfInfo(rounds: rounds, salt: salt);
  }
}

/// KEK = PBKDF2-HMAC-SHA256(passphrase without outer spaces, UTF-8; salt;
/// rounds).
Future<List<int>> deriveKek({
  required String passphrase,
  required List<int> salt,
  required int rounds,
  Kdf kdf = const Pbkdf2Kdf(),
}) {
  if (rounds < kOnlineKdfMinRounds || rounds > kOnlineKdfMaxRounds) {
    throw const OnlineKeyException('badKdf');
  }
  return kdf.deriveKey(
    passphrase: utf8.encode(passphrase.trim()),
    salt: salt,
    rounds: rounds,
  );
}

String _wrapAad(String userId) => 'aurora/1/wrap/$userId';

/// wrapped = base64url(nonce 12 || AES-256-GCM(KEK, data key)).
Future<String> wrapDataKey({
  required List<int> kek,
  required List<int> dataKey,
  required String userId,
  List<int>? nonce,
}) async {
  final nonceBytes = nonce ?? secureNonce(kOnlineNonceLength);
  if (nonceBytes.length != kOnlineNonceLength) {
    throw const OnlineKeyException('badNonce');
  }
  final box = await AesGcm.with256bits().encrypt(
    dataKey,
    secretKey: SecretKey(kek),
    nonce: nonceBytes,
    aad: utf8.encode(_wrapAad(userId)),
  );
  return b64url(box.concatenation());
}

/// Open the wrapped data key. A wrong passphrase and a changed byte or user
/// id both fail the check and give [OnlineProblem.wrongPassphrase].
Future<List<int>> openWrapped({
  required String wrapped,
  required List<int> kek,
  required String userId,
}) async {
  try {
    final raw = tryB64url(wrapped);
    if (raw == null ||
        raw.length < kOnlineNonceLength + 16 ||
        raw.length > 400) {
      throw const OnlineException(OnlineProblem.wrongPassphrase);
    }
    final nonce = raw.sublist(0, kOnlineNonceLength);
    final macBytes = raw.sublist(raw.length - 16);
    final cipher = raw.sublist(kOnlineNonceLength, raw.length - 16);
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(cipher, nonce: nonce, mac: Mac(macBytes)),
      secretKey: SecretKey(kek),
      aad: utf8.encode(_wrapAad(userId)),
    );
    if (clear.length != kOnlineKeyLength) {
      throw const OnlineException(OnlineProblem.wrongPassphrase);
    }
    return clear;
  } on OnlineException {
    rethrow;
  } catch (_) {
    throw const OnlineException(OnlineProblem.wrongPassphrase);
  }
}

/// The keys derived from the data key: rows and names.
final class OnlineKeys {
  OnlineKeys._(this.dataKey, this.rowsKey, this.namesKey);

  final SecretKeyData dataKey;
  final SecretKeyData rowsKey;
  final SecretKeyData namesKey;

  /// From the 32-byte data key by HKDF-SHA256 with an empty salt.
  static Future<OnlineKeys> fromDataKey(List<int> dataKey) async {
    if (dataKey.length != kOnlineKeyLength) {
      throw const OnlineKeyException('badKey');
    }
    final rows = await _hkdf(dataKey, 'aurora/1/rows');
    final names = await _hkdf(dataKey, 'aurora/1/names');
    return OnlineKeys._(
      SecretKeyData(dataKey, overwriteWhenDestroyed: true),
      SecretKeyData(rows, overwriteWhenDestroyed: true),
      SecretKeyData(names, overwriteWhenDestroyed: true),
    );
  }

  static Future<List<int>> _hkdf(List<int> dataKey, String info) async {
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: kOnlineKeyLength);
    final derived = await hkdf.deriveKey(
      secretKey: SecretKey(dataKey),
      nonce: const <int>[],
      info: utf8.encode(info),
    );
    return derived.extractBytes();
  }
}

/// k = base64url(HMAC-SHA256(names key, table + "\0" + primary keys joined
/// with "\0")), 43 characters.
Future<String> rowName({
  required OnlineKeys keys,
  required String table,
  required List<Object?> primaryKey,
}) async {
  final message = <int>[
    ...utf8.encode(table),
    0,
    ...utf8.encode(primaryKey.map((value) => '$value').join('\u0000')),
  ];
  final mac = await Hmac.sha256().calculateMac(
    message,
    secretKey: keys.namesKey,
  );
  return b64url(mac.bytes);
}

/// JSON text of one row, without the padding.
String _rowJson({
  required int version,
  required String table,
  required List<Object?> primaryKey,
  required Map<String, Object?>? data,
}) {
  Map<String, Object?>? sorted;
  if (data != null) {
    final names = data.keys.toList()..sort();
    sorted = <String, Object?>{for (final name in names) name: data[name]};
  }
  return jsonEncode(<String, Object?>{
    'v': version,
    't': table,
    'p': primaryKey,
    'd': sorted,
  });
}

/// The row text: JSON with the SQL column names, filled with spaces to a
/// multiple of 256 bytes.
String buildRowText({
  required String table,
  required List<Object?> primaryKey,
  required Map<String, Object?>? data,
  int version = kOnlineSchemaVersion,
}) {
  final json = _rowJson(
    version: version,
    table: table,
    primaryKey: primaryKey,
    data: data,
  );
  final length = utf8.encode(json).length;
  final pad = (kOnlinePadTo - length % kOnlinePadTo) % kOnlinePadTo;
  return json + ' ' * pad;
}

String _rowAad(String userId, int epoch, String k, int stamp) =>
    'aurora/1/row/$userId/$epoch/$k/$stamp';

/// A row locked for the server.
final class SealedRow {
  const SealedRow({
    required this.k,
    required this.stamp,
    required this.body,
    required this.textHash,
  });

  final String k;
  final int stamp;
  final String body;

  /// SHA-256 of the plaintext, kept in sync_marks to skip unchanged rows.
  final String textHash;
}

/// Lock one row (or its deletion) with the rows key.
Future<SealedRow> sealRow({
  required OnlineKeys keys,
  required String userId,
  required int epoch,
  required String table,
  required List<Object?> primaryKey,
  required Map<String, Object?>? data,
  required int stamp,
  List<int>? nonce,
}) async {
  final k = await rowName(keys: keys, table: table, primaryKey: primaryKey);
  final text = buildRowText(table: table, primaryKey: primaryKey, data: data);
  final nonceBytes = nonce ?? secureNonce(kOnlineNonceLength);
  if (nonceBytes.length != kOnlineNonceLength) {
    throw const OnlineKeyException('badNonce');
  }
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode(text),
    secretKey: keys.rowsKey,
    nonce: nonceBytes,
    aad: utf8.encode(_rowAad(userId, epoch, k, stamp)),
  );
  return SealedRow(
    k: k,
    stamp: stamp,
    body: b64url(box.concatenation()),
    textHash: hashText(text),
  );
}

/// A row opened from the server, ready to write.
final class OpenedRow {
  const OpenedRow({
    required this.version,
    required this.table,
    required this.primaryKey,
    required this.data,
    required this.k,
    required this.stamp,
    required this.textHash,
  });

  final int version;
  final String table;
  final List<Object?> primaryKey;

  /// Null when the row was deleted.
  final Map<String, Object?>? data;
  final String k;
  final int stamp;

  /// SHA-256 of the exact text that was opened.
  final String textHash;

  bool get deleted => data == null;
}

/// Open a row from the server. Returns null when it does not open or when
/// its table and key do not give [k]; the caller skips and counts it. A row
/// made by a newer app throws [OnlineProblem.newerApp].
Future<OpenedRow?> openRow({
  required OnlineKeys keys,
  required String userId,
  required int epoch,
  required String k,
  required int stamp,
  required String body,
}) async {
  final List<int> clear;
  final String text;
  try {
    final raw = tryB64url(body);
    if (raw == null ||
        raw.length < kOnlineNonceLength + 16 ||
        raw.length > 400000) {
      return null;
    }
    final nonce = raw.sublist(0, kOnlineNonceLength);
    final mac = raw.sublist(raw.length - 16);
    final cipher = raw.sublist(kOnlineNonceLength, raw.length - 16);
    final bytes = await AesGcm.with256bits().decrypt(
      SecretBox(cipher, nonce: nonce, mac: Mac(mac)),
      secretKey: keys.rowsKey,
      aad: utf8.encode(_rowAad(userId, epoch, k, stamp)),
    );
    clear = bytes;
    text = utf8.decode(clear);
  } catch (_) {
    return null;
  }

  final int version;
  final String table;
  final List<Object?> primaryKey;
  Map<String, Object?>? data;
  try {
    if (utf8.encode(text).length % kOnlinePadTo != 0) return null;
    final decoded = jsonDecode(text);
    if (decoded is! Map) return null;
    final v = decoded['v'];
    final t = decoded['t'];
    final p = decoded['p'];
    final d = decoded['d'];
    if (v is! int || t is! String || p is! List) return null;
    if (d != null && d is! Map) return null;
    primaryKey = List<Object?>.of(p);
    table = t;
    version = v;
    data = null;
    if (d is Map) {
      data = <String, Object?>{};
      for (final entry in d.entries) {
        if (entry.key is String) {
          data[entry.key as String] = entry.value;
        }
      }
    }
  } catch (_) {
    return null;
  }

  if (version > kOnlineSchemaVersion) {
    throw const OnlineException(OnlineProblem.newerApp);
  }
  if (version < 1) return null;

  try {
    final expected = await rowName(
      keys: keys,
      table: table,
      primaryKey: primaryKey,
    );
    if (expected != k) return null;
  } catch (_) {
    return null;
  }

  return OpenedRow(
    version: version,
    table: table,
    primaryKey: primaryKey,
    data: data,
    k: k,
    stamp: stamp,
    textHash: hashText(text),
  );
}
