/// Restores a browser's kept rows into its new in-memory database.
///
/// The core engine owns this as [OnlineSync.restore]. This fallback is only
/// used while that method is still unconnected, so the browser keeps working
/// with the same row, mark and cursor rules.
library;

import 'package:drift/drift.dart';

import '../../data/aurora_database.dart';
import '../core/api.dart';
import '../core/crypto.dart';
import '../core/rows.dart';
import '../core/sync.dart';

Future<bool> restoreFromCache({
  required OnlineSync sync,
  required AuroraDatabase db,
  required List<OnlinePullRow> rows,
  required int cursor,
  required List<OnlinePushedRow> waiting,
}) async {
  try {
    await sync.restore(rows: rows, cursor: cursor, waiting: waiting);
    return true;
  } on UnimplementedError {
    await _restoreHere(
      sync: sync,
      db: db,
      rows: rows,
      cursor: cursor,
      waiting: waiting,
    );
    return false;
  }
}

final class _Entry {
  _Entry(this.row, this.fromWaiting);

  final OpenedRow row;
  final bool fromWaiting;
}

Future<void> _restoreHere({
  required OnlineSync sync,
  required AuroraDatabase db,
  required List<OnlinePullRow> rows,
  required int cursor,
  required List<OnlinePushedRow> waiting,
}) async {
  final SyncSchema schema = await SyncSchema.load(db);
  final Map<String, _Entry> merged = <String, _Entry>{};

  void put(OpenedRow row, bool fromWaiting) {
    final String key = '${row.table}\u0000${encodePk(row.primaryKey)}';
    final _Entry? old = merged[key];
    if (old == null ||
        row.stamp > old.row.stamp ||
        (row.stamp == old.row.stamp && fromWaiting && !old.fromWaiting)) {
      merged[key] = _Entry(row, fromWaiting);
    }
  }

  for (final OnlinePullRow item in rows) {
    final OpenedRow? opened = await openRow(
      keys: sync.keys,
      userId: sync.userId,
      epoch: sync.epoch,
      k: item.k,
      stamp: item.stamp,
      body: item.body,
    );
    if (opened != null) put(opened, false);
  }
  for (final OnlinePushedRow item in waiting) {
    final OpenedRow? opened = await openRow(
      keys: sync.keys,
      userId: sync.userId,
      epoch: sync.epoch,
      k: item.k,
      stamp: item.stamp,
      body: item.body,
    );
    if (opened != null) put(opened, true);
  }

  var lastStamp = 0;
  for (final _Entry entry in merged.values) {
    if (entry.row.stamp > lastStamp) lastStamp = entry.row.stamp;
  }

  final List<_Entry> writes =
      merged.values
          .where((_Entry e) => !e.row.deleted && schema[e.row.table] != null)
          .toList()
        ..sort((_Entry a, _Entry b) {
          final int table = schema[a.row.table]!.position.compareTo(
            schema[b.row.table]!.position,
          );
          if (table != 0) return table;
          return a.row.stamp.compareTo(b.row.stamp);
        });
  final List<_Entry> deletes =
      merged.values
          .where((_Entry e) => e.row.deleted && schema[e.row.table] != null)
          .toList()
        ..sort((_Entry a, _Entry b) {
          final int table = schema[b.row.table]!.position.compareTo(
            schema[a.row.table]!.position,
          );
          if (table != 0) return table;
          return a.row.stamp.compareTo(b.row.stamp);
        });

  await db.transaction(() async {
    await db.customStatement('UPDATE sync_state SET applying = 1 WHERE id = 1');
    await db.customStatement('PRAGMA defer_foreign_keys = ON');
    for (final _Entry entry in writes) {
      final OpenedRow row = entry.row;
      final SyncTable table = schema[row.table]!;
      final Map<String, Object?> full = <String, Object?>{
        for (var i = 0; i < table.primaryKey.length; i++)
          table.primaryKey[i]: row.primaryKey[i],
        ...?row.data,
      };
      await writeRow(db, schema, row.table, full);
      await _mark(db, row, entry.fromWaiting);
    }
    for (final _Entry entry in deletes) {
      final OpenedRow row = entry.row;
      await deleteRow(db, schema, row.table, row.primaryKey);
      await _mark(db, row, entry.fromWaiting);
    }
    await db.customStatement(
      'INSERT INTO settings (key, type, value) VALUES (?, ?, ?) '
      'ON CONFLICT (key) DO UPDATE SET type = excluded.type, '
      'value = excluded.value',
      <Object?>['online.cursor', 'string', '${sync.epoch}:$cursor'],
    );
    await db.customStatement(
      'UPDATE sync_state SET following = 1, applying = 0, '
      'last_stamp = MAX(last_stamp, ?) WHERE id = 1',
      <Object?>[lastStamp],
    );
    await db.customStatement('UPDATE sync_state SET applying = 0 WHERE id = 1');
  });
}

Future<void> _mark(AuroraDatabase db, OpenedRow row, bool dirty) async {
  await db.customUpdate(
    'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) VALUES (?, ?, ?, ?, ?) '
    'ON CONFLICT (tbl, pk) DO UPDATE SET stamp = excluded.stamp, '
    'dirty = excluded.dirty, sent = excluded.sent',
    variables: <Variable>[
      Variable<String>(row.table),
      Variable<String>(encodePk(row.primaryKey)),
      Variable<int>(row.stamp),
      Variable<int>(dirty ? 1 : 0),
      Variable<Object>(dirty ? null : row.textHash),
    ],
    updates: {db.syncMarks},
  );
}
