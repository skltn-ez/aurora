/// Repository for task groups (e.g. Study, Work).
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// The seven group colours, as fully opaque ARGB integers, in order.
const kGroupColors = [
  ('Violet', 0xFF7B4FD9),
  ('Teal', 0xFF0E8A8A),
  ('Brick', 0xFFC2472D),
  ('Sky', 0xFF2E8BD8),
  ('Pink', 0xFFD6457A),
  ('Amber', 0xFFB87400),
  ('Olive', 0xFF6B7F1E),
];

/// Reason a group name is invalid.
enum GroupNameReason { empty, tooLong, taken }

/// Exception thrown when a group name is invalid.
class GroupNameProblem implements Exception {
  final GroupNameReason reason;
  GroupNameProblem(this.reason);
  @override
  String toString() => 'GroupNameProblem[$reason]';
}

class GroupRepository {
  GroupRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  /// Watch for group changes, ordered by position then createdAtUtc.
  Stream<List<TaskGroup>> watchGroups() =>
      watchTables(db, [db.taskGroups], groups);

  /// Ordered list of groups (by position then createdAtUtc).
  Future<List<TaskGroup>> groups() =>
      (db.select(db.taskGroups)..orderBy([
            (g) => OrderingTerm.asc(g.position),
            (g) => OrderingTerm.asc(g.createdAtUtc),
          ]))
          .get();

  /// Finds a group by name, case- and outer-space-insensitive.
  Future<TaskGroup?> findByName(String name) async {
    final normalized = _normalize(name);
    if (normalized.isEmpty) return null;
    for (final g in await groups()) {
      if (_normalize(g.name) == normalized) return g;
    }
    return null;
  }

  /// Create a new group.
  Future<TaskGroup> createGroup({
    required String name,
    required int color,
    String who = 'user',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw GroupNameProblem(GroupNameReason.empty);
    if (trimmed.length > 20) throw GroupNameProblem(GroupNameReason.tooLong);
    if (await findByName(trimmed) != null) {
      throw GroupNameProblem(GroupNameReason.taken);
    }
    if (!_isValidColor(color)) throw ArgumentError.value(color, 'color');

    final id = newId();
    final now = ctx.clock().toUtc().toIso8601String();

    await db.transaction(() async {
      await db
          .into(db.taskGroups)
          .insert(
            TaskGroupsCompanion(
              id: Value(id),
              name: Value(trimmed),
              color: Value(color),
              position: const Value(0),
              createdAtUtc: Value(now),
            ),
          );

      final after = {'group:$id': await _snap.group(id)};
      await _recorder.record(
        who: who,
        kind: 'task',
        summary: 'Added $trimmed group',
        before: const {},
        after: after,
      );
    });

    return TaskGroup(
      id: id,
      name: trimmed,
      color: color,
      position: 0,
      createdAtUtc: now,
    );
  }

  /// Update a group by id.
  Future<TaskGroup> updateGroup(
    String id, {
    String? name,
    int? color,
    String who = 'user',
  }) async {
    final existing = await (db.select(
      db.taskGroups,
    )..where((g) => g.id.equals(id))).getSingleOrNull();
    if (existing == null) throw StateError('group $id is gone');

    final nameToUse = name ?? existing.name;
    final colorToUse = color ?? existing.color;

    final trimmed = nameToUse.trim();
    if (trimmed.isEmpty) throw GroupNameProblem(GroupNameReason.empty);
    if (trimmed.length > 20) throw GroupNameProblem(GroupNameReason.tooLong);
    if (_normalize(existing.name) != _normalize(trimmed)) {
      if (await findByName(trimmed) != null) {
        throw GroupNameProblem(GroupNameReason.taken);
      }
    }

    if (!_isValidColor(colorToUse)) {
      throw ArgumentError.value(colorToUse, 'color');
    }

    if (existing.name == trimmed && existing.color == colorToUse) {
      return existing;
    }

    await db.transaction(() async {
      final before = {'group:$id': await _snap.group(id)};
      await (db.update(db.taskGroups)..where((g) => g.id.equals(id))).write(
        TaskGroupsCompanion(name: Value(trimmed), color: Value(colorToUse)),
      );
      final after = {'group:$id': await _snap.group(id)};
      await _recorder.record(
        who: who,
        kind: 'task',
        summary: 'Changed the $trimmed group',
        before: before,
        after: after,
      );
    });

    return TaskGroup(
      id: id,
      name: trimmed,
      color: colorToUse,
      position: existing.position,
      createdAtUtc: existing.createdAtUtc,
    );
  }

  /// Delete a group by id. Its tasks keep existing with groupId null.
  Future<TaskGroup> deleteGroup(String id, {String who = 'user'}) async {
    final existing = await (db.select(
      db.taskGroups,
    )..where((g) => g.id.equals(id))).getSingleOrNull();
    if (existing == null) throw StateError('group $id is gone');

    final tasksInGroup = await (db.select(
      db.tasks,
    )..where((t) => t.groupId.equals(id))).get();

    await db.transaction(() async {
      final before = <String, Object?>{'group:$id': await _snap.group(id)};
      for (final t in tasksInGroup) {
        before['task:${t.id}'] = await _snap.task(t.id);
      }

      // Tasks keep existing; their groupId becomes null.
      await (db.update(db.tasks)..where((t) => t.groupId.equals(id))).write(
        const TasksCompanion(groupId: Value<String?>(null)),
      );
      await (db.delete(db.taskGroups)..where((g) => g.id.equals(id))).go();

      final after = <String, Object?>{'group:$id': null};
      for (final t in tasksInGroup) {
        after['task:${t.id}'] = await _snap.task(t.id);
      }
      await _recorder.record(
        who: who,
        kind: 'task',
        summary: 'Deleted ${existing.name} group',
        before: before,
        after: after,
      );
    });

    return existing;
  }

  /// The first colour from [kGroupColors] that no group currently uses, or the
  /// first colour when all are used.
  Future<int> nextColor() async {
    final used = <int>{};
    for (final g in await groups()) {
      used.add(g.color);
    }
    for (final (_, color) in kGroupColors) {
      if (!used.contains(color)) return color;
    }
    return kGroupColors.first.$2;
  }

  bool _isValidColor(int color) => kGroupColors.any((pair) => pair.$2 == color);

  String _normalize(String name) => name.trim().toLowerCase();
}
