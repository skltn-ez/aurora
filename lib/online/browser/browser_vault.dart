/// What the browser remembers between visits.
///
/// The rows are kept exactly as they came from the server, locked. The
/// waiting changes are locked too. The only readable entries are the sign-in
/// tokens, the epoch, the cursor and the (non-secret) key derivation settings.
/// With "Stay unlocked here" the data key is kept under a browser key that
/// the page can use but not read out.
library;

import '../core/api.dart';
import '../core/keeping.dart';

final class VaultSnapshot {
  const VaultSnapshot({
    this.tokens,
    this.epoch,
    this.kdfJson,
    this.wrapped,
    this.rows = const <OnlinePullRow>[],
    this.cursor = 0,
    this.waiting = const <OnlinePushedRow>[],
    this.hasStayKey = false,
    this.prepared,
  });

  final OnlineTokens? tokens;
  final int? epoch;
  final Object? kdfJson;
  final String? wrapped;
  final List<OnlinePullRow> rows;
  final int cursor;
  final List<OnlinePushedRow> waiting;
  final bool hasStayKey;
  final PreparedCopy? prepared;
}

/// The browser's store of locked rows and keys.
abstract class BrowserVault implements TokenStore, OnlineKeeper, OnlineCache {
  /// Everything kept now. Locked rows are decoded only as far as their
  /// ciphertext, never opened.
  Future<VaultSnapshot> readSnapshot();

  /// Records the copy's epoch and its non-secret key settings. A null value
  /// leaves the stored setting as it was.
  Future<void> saveCopyMeta({
    required int epoch,
    Object? kdfJson,
    String? wrapped,
  });

  /// Adds pulled rows (keeping the highest seq for each k) and the cursor in
  /// one transaction.
  Future<void> savePulled(int epoch, List<OnlinePullRow> rows, int cursor);

  /// Replaces this browser's waiting changes.
  Future<void> saveWaiting(int epoch, List<OnlinePushedRow> rows);

  /// Keeps [dataKey] under a non-extractable browser key.
  Future<void> saveStayKey(List<int> dataKey);

  /// The kept data key, or null when there is none or it cannot be opened.
  Future<List<int>?> readStayKey();

  Future<void> clearStayKey();

  /// Forgets the locked copy and every key, keeping the sign-in.
  Future<void> forgetCopy();

  /// Forgets everything, including the sign-in.
  Future<void> clearAll();

  /// A new copy that is being uploaded, or null.
  Future<void> savePrepared(PreparedCopy? copy);

  @override
  Future<void> pulled(int epoch, List<OnlinePullRow> rows, int cursor) =>
      savePulled(epoch, rows, cursor);

  @override
  Future<void> waiting(int epoch, List<OnlinePushedRow> rows) =>
      saveWaiting(epoch, rows);

  @override
  Future<void> copyPrepared(PreparedCopy copy) => savePrepared(copy);

  @override
  Future<void> copyLive(int epoch, List<int> dataKey) async {
    await saveCopyMeta(epoch: epoch);
    await saveStayKey(dataKey);
    await savePrepared(null);
  }
}
