/// Aurora online: what the engine hands out to be kept. The phone keeps keys
/// in secure storage, the browser keeps locked rows in IndexedDB.
library;

import 'dart:convert';

import '../online_ports.dart';
import 'api.dart';
import 'crypto.dart';

/// A new copy that is being uploaded. Kept in secure storage until it is
/// done, so it can carry on after the app was closed without asking for the
/// passphrase again. [toString] never shows the key.
final class PreparedCopy {
  const PreparedCopy({
    required this.move,
    required this.kdf,
    required this.wrapped,
    required this.dataKey,
    this.epoch,
  });

  /// [OnlineMove.firstUpload] or [OnlineMove.newPassphrase].
  final OnlineMove move;
  final KdfInfo kdf;
  final String wrapped;
  final List<int> dataKey;

  /// The number the server gave it, once known.
  final int? epoch;

  PreparedCopy withEpoch(int epoch) => PreparedCopy(
    move: move,
    kdf: kdf,
    wrapped: wrapped,
    dataKey: dataKey,
    epoch: epoch,
  );

  /// For secure storage only.
  String encode() => jsonEncode(<String, Object?>{
    'move': move.name,
    'kdf': kdf.toJson(),
    'wrapped': wrapped,
    'key': b64url(dataKey),
    'epoch': epoch,
  });

  /// Null when [text] is not one.
  static PreparedCopy? decode(String? text) {
    if (text == null) return null;
    try {
      final map = jsonDecode(text) as Map<String, Object?>;
      return PreparedCopy(
        move: OnlineMove.values.byName(map['move']! as String),
        kdf: KdfInfo.parse(map['kdf']),
        wrapped: map['wrapped']! as String,
        dataKey: tryB64url(map['key']! as String)!,
        epoch: map['epoch'] as int?,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'PreparedCopy(${move.name})';
}

/// Keeps the keys. Both calls must be finished on disk when they return.
abstract interface class OnlineKeeper {
  /// Called before the first row is uploaded and again with the epoch before
  /// the commit. Until [copyLive], both the old key and this are kept.
  Future<void> copyPrepared(PreparedCopy copy);

  /// [epoch] with [dataKey] is the live copy now. Forgets the prepared one.
  Future<void> copyLive(int epoch, List<int> dataKey);
}

/// Keeps locked rows between visits. Only a browser has one.
abstract interface class OnlineCache {
  /// Rows as they came from the server, and how far was read. Also called
  /// with no rows when only [cursor] moved.
  Future<void> pulled(int epoch, List<OnlinePullRow> rows, int cursor);

  /// Every change made here that is not online yet, locked. Replaces the
  /// list from the last call.
  Future<void> waiting(int epoch, List<OnlinePushedRow> rows);
}
