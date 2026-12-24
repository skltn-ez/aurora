/// Aurora online's secure storage on the phone. Keys and tokens never reach
/// the database, an export, a log or an error.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api.dart';
import '../core/crypto.dart' show kOnlineKeyLength, tryB64url;

/// The storage Aurora online needs. Tests use an in-memory copy.
abstract interface class OnlineSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The phone's secure storage, with the same options as the key vault:
/// Android Keystore, iOS Keychain.
final class FlutterOnlineSecretStore implements OnlineSecretStore {
  const FlutterOnlineSecretStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Every key this package keeps starts with this.
const String kOnlineKeyPrefix = 'aurora.online.';
const String kOnlineTokensKey = '${kOnlineKeyPrefix}tokens';
const String kOnlineUserIdKey = '${kOnlineKeyPrefix}userId';
const String kOnlineEmailKey = '${kOnlineKeyPrefix}email';
const String kOnlineEpochKey = '${kOnlineKeyPrefix}epoch';
const String kOnlineDataKeyKey = '${kOnlineKeyPrefix}dataKey';
const String kOnlinePreparedKey = '${kOnlineKeyPrefix}prepared';
const String kOnlineJoiningKey = '${kOnlineKeyPrefix}joining';

/// Kept while the other devices still have to be signed out.
const String kOnlineSignOutKey = '${kOnlineKeyPrefix}signOut';

/// The sign-in tokens in secure storage, in the shape [OnlineApi] needs.
final class SecureTokenStore implements TokenStore {
  SecureTokenStore(this._store);

  final OnlineSecretStore _store;

  @override
  Future<OnlineTokens?> read() async {
    try {
      final String? raw = await _store.read(kOnlineTokensKey);
      if (raw == null) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final String? access = decoded['access'] as String?;
      final String? refresh = decoded['refresh'] as String?;
      final String? userId = decoded['userId'] as String?;
      final Object? expires = decoded['expiresAt'];
      final String? email = decoded['email'] as String?;
      if (access == null ||
          refresh == null ||
          userId == null ||
          expires is! int) {
        return null;
      }
      return OnlineTokens(
        accessToken: access,
        refreshToken: refresh,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(expires, isUtc: true),
        userId: userId,
        email: email,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(OnlineTokens tokens) async {
    await _store.write(
      kOnlineTokensKey,
      jsonEncode(<String, Object?>{
        'access': tokens.accessToken,
        'refresh': tokens.refreshToken,
        'expiresAt': tokens.expiresAt.toUtc().millisecondsSinceEpoch,
        'userId': tokens.userId,
        'email': tokens.email,
      }),
    );
  }

  @override
  Future<void> clear() async {
    try {
      await _store.delete(kOnlineTokensKey);
    } catch (_) {
      // A token that cannot be forgotten is still not used: the account is
      // signed out in memory.
    }
  }
}

/// Decodes the kept data key, or null when the stored text is not one.
List<int>? decodeDataKey(String? text) {
  if (text == null) return null;
  final List<int>? bytes = tryB64url(text);
  if (bytes == null || bytes.length != kOnlineKeyLength) return null;
  return bytes;
}
