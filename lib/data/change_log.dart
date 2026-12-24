/// The change log: every mutation writes one row (plus its entity targets) in
/// the same transaction, which powers Analytics history and Undo.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import 'aurora_database.dart';
import 'ids.dart';
import 'settings_keys.dart';
import 'time.dart';

/// Writes change-log rows. Must be called inside [AuroraDatabase.transaction]
/// together with the data writes it describes.
class ChangeRecorder {
  ChangeRecorder(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  Future<bool> _trackingOn() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(SettingKeys.trackChanges))).getSingleOrNull();
    return row?.value != 'false';
  }

  /// Record one change.
  ///
  /// [before] and [after] map each `kind:id` target to its snapshot (or null
  /// when the entity did not / no longer exists). [visible] defaults to the
  /// `trackChanges` setting; pass it explicitly for the toggle itself.
  Future<String> record({
    required String who,
    required String kind,
    required String summary,
    required Map<String, Object?> before,
    required Map<String, Object?> after,
    bool? visible,
    String? undoOf,
  }) async {
    final id = newId();
    final now = ctx.clock();
    final targets = {...before.keys, ...after.keys}.toList()..sort();
    final vis = visible ?? await _trackingOn();

    final latest =
        await (db.select(db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingleOrNull();
    final seq = (latest?.seq ?? 0) + 1;

    await db
        .into(db.changeLogs)
        .insert(
          ChangeLogsCompanion.insert(
            id: id,
            seq: seq,
            atUtc: now.toUtc().toIso8601String(),
            day: dayKey(now),
            zone: ctx.zoneName,
            who: who,
            kind: kind,
            summary: summary,
            beforeState: Value(jsonEncode(before)),
            afterState: Value(jsonEncode(after)),
            visible: Value(vis),
            undoOf: Value(undoOf),
          ),
        );
    for (final target in targets) {
      await db
          .into(db.changeTargets)
          .insert(ChangeTargetsCompanion.insert(changeId: id, target: target));
    }
    return id;
  }
}

/// Applies snapshot reverts for Undo. Used by [ChangeRepository.undo].
class ChangeApplier {
  ChangeApplier(this.db);

  final AuroraDatabase db;

  Map<String, dynamic> _data(Map<String, Object?> snap) =>
      Map<String, dynamic>.from(snap['data']! as Map);

  List<Map<String, dynamic>> _children(Map<String, Object?> snap, String key) =>
      ((snap[key] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  /// Delete an entity and its children (children cascade via foreign keys).
  Future<void> _delete(String kind, String id) async {
    switch (kind) {
      case 'task':
        await (db.delete(db.tasks)..where((t) => t.id.equals(id))).go();
      case 'habit':
        await (db.delete(db.habits)..where((h) => h.id.equals(id))).go();
      case 'meal':
        await (db.delete(db.meals)..where((m) => m.id.equals(id))).go();
      case 'transaction':
        await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
      case 'category':
        await (db.delete(db.categories)..where((c) => c.id.equals(id))).go();
      case 'bill':
        await (db.delete(db.bills)..where((b) => b.id.equals(id))).go();
      case 'event':
        await (db.delete(
          db.calendarEvents,
        )..where((e) => e.id.equals(id))).go();
      case 'suggestion':
        await (db.delete(db.suggestions)..where((s) => s.id.equals(id))).go();
      case 'memory':
        await (db.delete(db.memoryFacts)..where((f) => f.id.equals(id))).go();
      case 'memoryProposal':
        await (db.delete(
          db.memoryProposals,
        )..where((p) => p.id.equals(id))).go();
      case 'wish':
        await (db.delete(db.wishes)..where((w) => w.id.equals(id))).go();
      case 'wishEntry':
        await (db.delete(db.wishEntries)..where((e) => e.id.equals(id))).go();
      case 'setting':
        await (db.delete(db.settings)..where((s) => s.key.equals(id))).go();
      case 'group':
        await (db.delete(db.taskGroups)..where((g) => g.id.equals(id))).go();
    }
  }

  Future<void> _insertChildren(
    String kind,
    String id,
    Map<String, Object?> snap,
  ) async {
    switch (kind) {
      case 'task':
        for (final c in _children(snap, 'completions')) {
          await db.into(db.taskCompletions).insert(TaskCompletion.fromJson(c));
        }
      case 'habit':
        for (final s in _children(snap, 'steps')) {
          await db.into(db.habitSteps).insert(HabitStep.fromJson(s));
        }
        for (final e in _children(snap, 'entries')) {
          await db.into(db.habitEntries).insert(HabitEntry.fromJson(e));
        }
      case 'meal':
        for (final i in _children(snap, 'items')) {
          await db.into(db.mealItems).insert(MealItem.fromJson(i));
        }
      case 'wish':
        for (final e in _children(snap, 'entries')) {
          await db.into(db.wishEntries).insert(WishEntry.fromJson(e));
        }
    }
  }

  Future<void> _clearChildren(String kind, String id) async {
    switch (kind) {
      case 'task':
        await (db.delete(
          db.taskCompletions,
        )..where((c) => c.taskId.equals(id))).go();
      case 'habit':
        await (db.delete(
          db.habitSteps,
        )..where((s) => s.habitId.equals(id))).go();
        await (db.delete(
          db.habitEntries,
        )..where((e) => e.habitId.equals(id))).go();
      case 'meal':
        await (db.delete(db.mealItems)..where((i) => i.mealId.equals(id))).go();
      case 'wish':
        await (db.delete(
          db.wishEntries,
        )..where((e) => e.wishId.equals(id))).go();
    }
  }

  /// Insert an entity (and children) from a snapshot.
  Future<void> insert(String kind, String id, Map<String, Object?> snap) async {
    switch (kind) {
      case 'task':
        await db.into(db.tasks).insert(Task.fromJson(_data(snap)));
      case 'habit':
        await db.into(db.habits).insert(Habit.fromJson(_data(snap)));
      case 'meal':
        await db.into(db.meals).insert(Meal.fromJson(_data(snap)));
      case 'transaction':
        await db
            .into(db.transactions)
            .insert(MoneyTransaction.fromJson(_data(snap)));
      case 'category':
        await db.into(db.categories).insert(Category.fromJson(_data(snap)));
      case 'bill':
        await db.into(db.bills).insert(Bill.fromJson(_data(snap)));
      case 'event':
        await db
            .into(db.calendarEvents)
            .insert(CalendarEvent.fromJson(_data(snap)));
      case 'suggestion':
        await db.into(db.suggestions).insert(Suggestion.fromJson(_data(snap)));
      case 'memory':
        await db.into(db.memoryFacts).insert(MemoryFact.fromJson(_data(snap)));
      case 'memoryProposal':
        await db
            .into(db.memoryProposals)
            .insert(MemoryProposal.fromJson(_data(snap)));
      case 'wish':
        await db.into(db.wishes).insert(Wish.fromJson(_data(snap)));
      case 'wishEntry':
        await db.into(db.wishEntries).insert(WishEntry.fromJson(_data(snap)));
      case 'setting':
        await db.into(db.settings).insert(Setting.fromJson(_data(snap)));
      case 'group':
        await db.into(db.taskGroups).insert(TaskGroup.fromJson(_data(snap)));
      default:
        return;
    }
    await _insertChildren(kind, id, snap);
  }

  // `update().write(entity)` skips null fields, so every full-row write goes
  // through `toCompanion(false)`: absent means "not in this update", null
  // means "clear the column".

  /// Replace one habit day from a compact snapshot: the habit row and that
  /// day's entry, leaving the steps and every other day untouched. Logging a
  /// day once wrote the whole habit, so undo of such a row used to rewind
  /// other days too; new rows carry `entriesDay` and only move their own day.
  Future<void> _updateHabitDay(String id, Map<String, Object?> snap) async {
    final day = snap['entriesDay']! as String;
    final habit = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(id))).getSingleOrNull();
    // The undo safety check normally catches a deleted habit first. If a
    // caller reaches here anyway, leave the missing row alone rather than
    // writing an entry that points at nothing.
    if (habit == null) return;
    await (db.update(db.habits)..where((h) => h.id.equals(id))).write(
      Habit.fromJson(_data(snap)).toCompanion(false),
    );
    final entries = _children(snap, 'entries');
    await (db.delete(
      db.habitEntries,
    )..where((e) => e.habitId.equals(id) & e.day.equals(day))).go();
    for (final e in entries) {
      final entry = HabitEntry.fromJson(e);
      if (entry.day != day || entry.habitId != id) continue;
      await db.into(db.habitEntries).insert(entry);
    }
  }

  /// Update an entity's row in place (keeps rowid, so foreign keys pointing
  /// at it survive) and replace its children from the snapshot.
  Future<void> update(String kind, String id, Map<String, Object?> snap) async {
    if (kind == 'habit' && snap['entriesDay'] != null) {
      await _updateHabitDay(id, snap);
      return;
    }
    switch (kind) {
      case 'task':
        await (db.update(db.tasks)..where((t) => t.id.equals(id))).write(
          Task.fromJson(_data(snap)).toCompanion(false),
        );
      case 'habit':
        await (db.update(db.habits)..where((h) => h.id.equals(id))).write(
          Habit.fromJson(_data(snap)).toCompanion(false),
        );
      case 'meal':
        await (db.update(db.meals)..where((m) => m.id.equals(id))).write(
          Meal.fromJson(_data(snap)).toCompanion(false),
        );
      case 'transaction':
        await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
          MoneyTransaction.fromJson(_data(snap)).toCompanion(false),
        );
      case 'category':
        await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
          Category.fromJson(_data(snap)).toCompanion(false),
        );
      case 'bill':
        await (db.update(db.bills)..where((b) => b.id.equals(id))).write(
          Bill.fromJson(_data(snap)).toCompanion(false),
        );
      case 'event':
        await (db.update(db.calendarEvents)..where((e) => e.id.equals(id)))
            .write(CalendarEvent.fromJson(_data(snap)).toCompanion(false));
      case 'suggestion':
        await (db.update(db.suggestions)..where((s) => s.id.equals(id))).write(
          Suggestion.fromJson(_data(snap)).toCompanion(false),
        );
      case 'memory':
        await (db.update(db.memoryFacts)..where((f) => f.id.equals(id))).write(
          MemoryFact.fromJson(_data(snap)).toCompanion(false),
        );
      case 'memoryProposal':
        await (db.update(db.memoryProposals)..where((p) => p.id.equals(id)))
            .write(MemoryProposal.fromJson(_data(snap)).toCompanion(false));
      case 'wish':
        await (db.update(db.wishes)..where((w) => w.id.equals(id))).write(
          Wish.fromJson(_data(snap)).toCompanion(false),
        );
      case 'wishEntry':
        await (db.update(db.wishEntries)..where((e) => e.id.equals(id))).write(
          WishEntry.fromJson(_data(snap)).toCompanion(false),
        );
      case 'group':
        await (db.update(db.taskGroups)..where((g) => g.id.equals(id))).write(
          TaskGroup.fromJson(_data(snap)).toCompanion(false),
        );
      case 'setting':
        final existing = await (db.select(
          db.settings,
        )..where((s) => s.key.equals(id))).getSingleOrNull();
        if (existing == null) {
          await db.into(db.settings).insert(Setting.fromJson(_data(snap)));
        } else {
          await (db.update(db.settings)..where((s) => s.key.equals(id))).write(
            Setting.fromJson(_data(snap)).toCompanion(false),
          );
        }
      default:
        return;
    }
    await _clearChildren(kind, id);
    await _insertChildren(kind, id, snap);
  }

  /// Revert one target to [prior]. [after] tells whether the entity existed
  /// after the original change (null = it had been deleted).
  Future<void> revert(
    String target,
    Map<String, Object?>? prior,
    Map<String, Object?>? after,
  ) async {
    final sep = target.indexOf(':');
    final kind = target.substring(0, sep);
    final id = target.substring(sep + 1);
    if (prior == null) {
      // The change created this entity: undo deletes it.
      await _delete(kind, id);
    } else if (after == null) {
      // The change deleted this entity: undo recreates it.
      await insert(kind, id, prior);
    } else {
      await update(kind, id, prior);
    }
  }
}

/// Deep equality for JSON-decoded values (maps compare by content).
bool jsonEquals(Object? a, Object? b) {
  if (a == b) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !jsonEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return false;
}

/// Decode a change-log row's before/after JSON into a target -> snapshot map.
Map<String, dynamic> decodeChangeState(String? raw) => raw == null
    ? <String, dynamic>{}
    : Map<String, dynamic>.from(jsonDecode(raw) as Map);

/// The snapshot stored for [target] in a decoded state map, or null.
Map<String, Object?>? snapshotAtTarget(
  Map<String, dynamic> state,
  String target,
) {
  if (!state.containsKey(target)) return null;
  final v = state[target];
  return v == null ? null : Map<String, Object?>.from(v as Map);
}
