/// Change history for Analytics, Undo, and the weekly insight bars.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';
import 'memory_repository.dart';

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

  /// The live state of [target], scoped to [day] when the change was a
  /// compact habit-day log, so a later log on another day is not "a change
  /// after this".
  Future<Map<String, Object?>?> _live(String target, String? day) {
    if (day == null || !target.startsWith('habit:')) {
      return _snap.capture(target);
    }
    return _snap.habitDay(target.substring(target.indexOf(':') + 1), day);
  }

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
    // lastUsedAtUtc is use-tracking, not a change, so it stays out of the
    // comparison for memory facts: using a fact must not block Undo.
    final currents = <String, Map<String, Object?>?>{};
    for (final t in targets) {
      final expected = snapshotAtTarget(after, t.target);
      final prior = snapshotAtTarget(before, t.target);
      final String? day = _habitDayOf(expected) ?? _habitDayOf(prior);
      final current = await _live(t.target, day);
      currents[t.target] = current;
      final isFact = t.target.startsWith('memory:');
      if (!jsonEquals(
        isFact ? _withoutLastUsed(current) : current,
        isFact
            ? _withoutLastUsed(expected)
            : _staleSnapshot(t.target, expected),
      )) {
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
          _keepLastUsed(
            t.target,
            _staleSnapshot(t.target, prior),
            currents[t.target],
          ),
          _staleSnapshot(t.target, expected),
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

    // Undoing a memory accept can leave its proposal pending while another
    // proposal already waits; at most one may be pending, so the undone one
    // goes back to a state that is neither pending nor declined (its key
    // stays re-proposable). The recorded undo state is adjusted to match.
    for (final t in targets) {
      if (!t.target.startsWith('memoryProposal:')) continue;
      final prior = snapshotAtTarget(before, t.target);
      final data = prior?['data'];
      if (data is! Map || data['state'] != MemoryProposalStates.pending) {
        continue;
      }
      final id = t.target.substring(t.target.indexOf(':') + 1);
      final pending = await (db.select(
        db.memoryProposals,
      )..where((p) => p.state.equals(MemoryProposalStates.pending))).get();
      if (pending.length <= 1 || !pending.any((p) => p.id == id)) continue;
      await (db.update(
        db.memoryProposals,
      )..where((p) => p.id.equals(id))).write(
        MemoryProposalsCompanion(state: Value(MemoryProposalStates.reverted)),
      );
      data['state'] = MemoryProposalStates.reverted;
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

  /// Run [body] and return exactly the changes it made, for an Undo button.
  ///
  /// Everything in [body] happens together or not at all. A screen keeps the
  /// result and passes it to [undoAction], so Undo never touches a change
  /// that something else made in the meantime.
  Future<UndoableAction> runUndoable(Future<void> Function() body) =>
      db.transaction(() async {
        final last =
            await (db.select(db.changeLogs)
                  ..orderBy([(c) => OrderingTerm.desc(c.seq)])
                  ..limit(1))
                .getSingleOrNull();
        await body();
        final made =
            await (db.select(db.changeLogs)
                  ..where((c) => c.seq.isBiggerThanValue(last?.seq ?? -1))
                  ..orderBy([(c) => OrderingTerm.desc(c.seq)]))
                .get();
        return UndoableAction([for (final c in made) c.id]);
      });

  /// Undo everything [action] did, newest first, or nothing at all when one
  /// part can no longer be undone.
  Future<UndoResult> undoAction(UndoableAction action) async {
    UndoResult result = const UndoNotFound('');
    try {
      await db.transaction(() async {
        for (final id in action.changeIds) {
          result = await undo(id);
          if (result is! UndoApplied) throw const _UndoStopped();
        }
      });
    } on _UndoStopped {
      // Rolled back; [result] says why.
    }
    return result;
  }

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

/// The `entriesDay` of a compact habit snapshot, or null for a full one.
String? _habitDayOf(Map<String, Object?>? snap) {
  final day = snap?['entriesDay'];
  return day is String ? day : null;
}

/// Snapshot copy without a memory fact's lastUsedAtUtc, for the undo
/// safety comparison. Other kinds pass through unchanged.
Map<String, Object?>? _withoutLastUsed(Map<String, Object?>? snap) {
  if (snap == null) return null;
  final data = snap['data'];
  if (data is! Map) return snap;
  return {
    ...snap,
    'data': Map<String, Object?>.from(data)..remove('lastUsedAtUtc'),
  };
}

/// For a memory fact being restored by an undo, keep the live
/// lastUsedAtUtc: rewinding "when it was last used" would lose real use
/// history. Every other target (and every delete/insert) passes through.
Map<String, Object?>? _keepLastUsed(
  String target,
  Map<String, Object?>? prior,
  Map<String, Object?>? current,
) {
  if (prior == null ||
      current == null ||
      !target.startsWith('memory:') ||
      prior['data'] is! Map ||
      current['data'] is! Map) {
    return prior;
  }
  final used = (current['data']! as Map)['lastUsedAtUtc'];
  return {
    ...prior,
    'data': Map<String, Object?>.from(prior['data']! as Map)
      ..['lastUsedAtUtc'] = used,
  };
}

/// A task snapshot saved before this version has no groupId key, while a
/// fresh snapshot has `groupId: null`. Normalize the saved "after" so the
/// undo safety check treats a missing groupId and a null one as equal.
Map<String, Object?>? _staleSnapshot(
  String target,
  Map<String, Object?>? expected,
) {
  final added = _addedColumns[target.substring(0, target.indexOf(':'))];
  final data = expected?['data'];
  if (added == null || data is! Map) return expected;
  return {
    ...expected!,
    'data': {...added, ...Map<String, Object?>.from(data)},
  };
}

/// Columns that came with a later version, with the value the upgrade gave
/// them. A change recorded before that version does not carry them.
const _addedColumns = <String, Map<String, Object?>>{
  'task': {'groupId': null},
  'habit': {
    'reminderEveryMinutes': null,
    'reminderUntilMinutes': null,
    'note': '',
    'atMost': false,
    'gapNudge': true,
  },
};

/// Revert phases in foreign-key-safe order: recreate parents before
/// children, update, then delete children before parents.
enum _Phase { insert, update, delete }

/// Parents sort before the rows that reference them (a transaction points at
/// a category, a bill at a task), so deletes run the rank backwards.
const _kindRank = {
  'category': 0,
  'group': 1,
  'task': 2,
  'habit': 3,
  'meal': 4,
  'event': 5,
  'suggestion': 6,
  'setting': 7,
  'transaction': 8,
  'bill': 9,
  'memory': 10,
  'memoryProposal': 11,
  'wish': 12,
  'wishEntry': 13,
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

class _UndoStopped implements Exception {
  const _UndoStopped();
}
