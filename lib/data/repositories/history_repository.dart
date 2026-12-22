/// Change history for Analytics, Undo, and the weekly insight bars.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

class HistoryRepository {
  HistoryRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _applier = ChangeApplier(db);
  late final _recorder = ChangeRecorder(db, ctx);

  ChangeEntry _entry(ChangeLog row) => ChangeEntry(
    id: row.id,
    seq: row.seq,
    atUtc: row.atUtc,
    day: row.day,
    who: row.who,
    kind: row.kind,
    summary: row.summary,
    undone: row.undone,
    undoOf: row.undoOf,
  );

  /// Change history, newest first. Only rows written while tracking was on
  /// are shown; rows kept for session Undo stay hidden.
  Stream<List<ChangeEntry>> watchHistory({
    String? kind,
    String? who,
    String? fromDay,
    String? toDay,
  }) => watchTables(db, [db.changeLogs], () async {
    final q = db.select(db.changeLogs)..where((c) => c.visible.equals(true));
    if (kind != null) q.where((c) => c.kind.equals(kind));
    if (who != null) q.where((c) => c.who.equals(who));
    if (fromDay != null) {
      q.where((c) => c.day.isBiggerThanValue(fromDay) | c.day.equals(fromDay));
    }
    if (toDay != null) {
      q.where((c) => c.day.isSmallerThanValue(toDay) | c.day.equals(toDay));
    }
    final rows = await (q..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    return rows.map(_entry).toList();
  });

  /// Undo a change-log row. Safe to call twice ([UndoAlreadyDone]) and
  /// refuses with [UndoConflict] when the entity changed again later.
  Future<UndoResult> undo(String changeId) => db.transaction(() async {
    final row = await (db.select(
      db.changeLogs,
    )..where((c) => c.id.equals(changeId))).getSingleOrNull();
    if (row == null) return UndoNotFound(changeId);
    if (row.undone) return UndoAlreadyDone(changeId);

    final targets = await (db.select(
      db.changeTargets,
    )..where((t) => t.changeId.equals(changeId))).get();
    final before = decodeChangeState(row.beforeState);
    final after = decodeChangeState(row.afterState);

    // Safety: the entity must still look exactly like the change left it.
    // If anything moved it since, undo would destroy that later work.
    for (final t in targets) {
      final expected = snapshotAtTarget(after, t.target);
      final current = await _snap.capture(t.target);
      if (!jsonEquals(current, expected)) {
        return UndoConflict(changeId, '${t.target} changed again after this');
      }
    }

    // Apply in an order foreign keys survive: recreate rows first (parents
    // before children), then update, then delete (children before parents).
    final reverts = <_Revert>[];
    for (final t in targets) {
      final prior = snapshotAtTarget(before, t.target);
      final expected = snapshotAtTarget(after, t.target);
      reverts.add(
        _Revert(
          t.target,
          prior,
          expected,
          prior == null
              ? _Phase.delete
              : expected == null
              ? _Phase.insert
              : _Phase.update,
        ),
      );
    }
    reverts.sort((a, b) {
      final p = a.phase.index.compareTo(b.phase.index);
      if (p != 0) return p;
      final ra = _kindRank[a.kind] ?? 50;
      final rb = _kindRank[b.kind] ?? 50;
      final r = a.phase == _Phase.delete ? rb.compareTo(ra) : ra.compareTo(rb);
      return r != 0 ? r : a.target.compareTo(b.target);
    });
    for (final r in reverts) {
      await _applier.revert(r.target, r.prior, r.after);
    }

    await (db.update(db.changeLogs)..where((c) => c.id.equals(changeId))).write(
      const ChangeLogsCompanion(undone: Value(true)),
    );

    // Undoing an undo row is a redo: the original change is live again.
    final originalId = row.undoOf;
    if (originalId != null) {
      await (db.update(db.changeLogs)..where((c) => c.id.equals(originalId)))
          .write(const ChangeLogsCompanion(undone: Value(false)));
    }

    final undoId = await _recorder.record(
      who: 'user',
      kind: row.kind,
      summary: 'Undid: ${row.summary}',
      before: after,
      after: before,
      undoOf: changeId,
    );
    return UndoApplied(undoId);
  });

  /// Undo the most recent change that has not been undone yet. Undo rows
  /// (rows with `undoOf` set) are skipped: they are the result of an undo,
  /// not a change the user can walk back past.
  Future<UndoResult?> undoLatest() async {
    final row =
        await (db.select(db.changeLogs)
              ..where((c) => c.undone.equals(false) & c.undoOf.isNull())
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return null;
    return undo(row.id);
  }

  /// Analytics: changes per day for the last 7 local days (oldest first),
  /// totals, the aurora share and per-kind counts. Visible rows only.
  Stream<AnalyticsSummary> watchAnalytics() =>
      watchTables(db, [db.changeLogs], () async {
        final today = ctx.today();
        final from = addDays(today, -6);
        final rows =
            await (db.select(db.changeLogs)..where(
                  (c) =>
                      c.visible.equals(true) &
                      (c.day.isBiggerThanValue(from) | c.day.equals(from)) &
                      (c.day.isSmallerThanValue(today) | c.day.equals(today)),
                ))
                .get();
        final daily = List<int>.filled(7, 0);
        var byAurora = 0;
        final byKind = <String, int>{};
        for (final r in rows) {
          final i = daysBetween(from, r.day);
          if (i >= 0 && i < 7) daily[i]++;
          if (r.who == 'aurora') byAurora++;
          byKind[r.kind] = (byKind[r.kind] ?? 0) + 1;
        }
        final total = daily.fold<int>(0, (a, b) => a + b);
        return AnalyticsSummary(
          total: total,
          byAurora: byAurora,
          daily: daily,
          byKind: byKind,
        );
      });

  /// Clear all history. Data stays; Undo rows go with it.
  Future<void> clearHistory() => db.transaction(() async {
    await db.delete(db.changeTargets).go();
    await db.delete(db.changeLogs).go();
  });
}

/// Revert phases in foreign-key-safe order: recreate parents before
/// children, update, then delete children before parents.
enum _Phase { insert, update, delete }

/// Parents sort before the rows that reference them (a transaction points at
/// a category, a bill at a task), so deletes run the rank backwards.
const _kindRank = {
  'category': 0,
  'task': 1,
  'habit': 2,
  'meal': 3,
  'event': 4,
  'suggestion': 5,
  'setting': 6,
  'transaction': 7,
  'bill': 8,
};

class _Revert {
  _Revert(this.target, this.prior, this.after, this.phase)
    : kind = target.substring(0, target.indexOf(':'));

  final String target;
  final String kind;
  final Map<String, Object?>? prior;
  final Map<String, Object?>? after;
  final _Phase phase;
}
