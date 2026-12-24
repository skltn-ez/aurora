/// Captures and restores entity snapshots for the change log.
///
/// A snapshot is a JSON-able map: `{'data': <row>, 'completions': [...],`
/// 'steps': [...], 'entries': [...], 'items': [...]}` with only the children
/// that exist for that entity kind. `null` means "did not exist".
library;

import 'package:drift/drift.dart';

import 'aurora_database.dart';

class Snapshots {
  Snapshots(this.db);

  final AuroraDatabase db;

  Future<Map<String, Object?>?> task(String id) async {
    final row = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final completions =
        await (db.select(db.taskCompletions)
              ..where((c) => c.taskId.equals(id))
              ..orderBy([(c) => OrderingTerm.asc(c.day)]))
            .get();
    return {
      'data': row.toJson(),
      'completions': completions.map((c) => c.toJson()).toList(),
    };
  }

  Future<Map<String, Object?>?> habit(String id) async {
    final row = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final steps =
        await (db.select(db.habitSteps)
              ..where((s) => s.habitId.equals(id))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get();
    final entries =
        await (db.select(db.habitEntries)
              ..where((e) => e.habitId.equals(id))
              ..orderBy([(e) => OrderingTerm.asc(e.day)]))
            .get();
    return {
      'data': row.toJson(),
      'steps': steps.map((s) => s.toJson()).toList(),
      'entries': entries.map((e) => e.toJson()).toList(),
    };
  }

  /// Like [habit], but only the entry of [day] (or none), plus
  /// `entriesDay`. Logging one day's entry must not copy every other day into
  /// the change log: that made history and the export grow with the square of
  /// the days.
  Future<Map<String, Object?>?> habitDay(String id, String day) async {
    final row = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final steps =
        await (db.select(db.habitSteps)
              ..where((s) => s.habitId.equals(id))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get();
    final entry =
        await (db.select(db.habitEntries)
              ..where((e) => e.habitId.equals(id) & e.day.equals(day)))
            .getSingleOrNull();
    return {
      'data': row.toJson(),
      'steps': steps.map((s) => s.toJson()).toList(),
      'entries': entry == null ? <Object?>[] : [entry.toJson()],
      'entriesDay': day,
    };
  }

  Future<Map<String, Object?>?> meal(String id) async {
    final row = await (db.select(
      db.meals,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final items =
        await (db.select(db.mealItems)
              ..where((i) => i.mealId.equals(id))
              ..orderBy([(i) => OrderingTerm.asc(i.id)]))
            .get();
    return {
      'data': row.toJson(),
      'items': items.map((i) => i.toJson()).toList(),
    };
  }

  Future<Map<String, Object?>?> transaction(String id) async {
    final row = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> category(String id) async {
    final row = await (db.select(
      db.categories,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> bill(String id) async {
    final row = await (db.select(
      db.bills,
    )..where((b) => b.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> event(String id) async {
    final row = await (db.select(
      db.calendarEvents,
    )..where((e) => e.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> suggestion(String id) async {
    final row = await (db.select(
      db.suggestions,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> memoryFact(String id) async {
    final row = await (db.select(
      db.memoryFacts,
    )..where((f) => f.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> memoryProposal(String id) async {
    final row = await (db.select(
      db.memoryProposals,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> wish(String id) async {
    final row = await (db.select(
      db.wishes,
    )..where((w) => w.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final entries =
        await (db.select(db.wishEntries)
              ..where((e) => e.wishId.equals(id))
              ..orderBy([
                (e) => OrderingTerm.asc(e.madeAtUtc),
                (e) => OrderingTerm.asc(e.id),
              ]))
            .get();
    return {
      'data': row.toJson(),
      'entries': entries.map((e) => e.toJson()).toList(),
    };
  }

  Future<Map<String, Object?>?> wishEntry(String id) async {
    final row = await (db.select(
      db.wishEntries,
    )..where((e) => e.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> setting(String key) async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  Future<Map<String, Object?>?> group(String id) async {
    final row = await (db.select(
      db.taskGroups,
    )..where((g) => g.id.equals(id))).getSingleOrNull();
    return row == null ? null : {'data': row.toJson()};
  }

  /// Snapshot for a `kind:id` target string, or null when unknown/missing.
  Future<Map<String, Object?>?> capture(String target) {
    final sep = target.indexOf(':');
    if (sep < 0) return Future.value(null);
    final kind = target.substring(0, sep);
    final id = target.substring(sep + 1);
    return switch (kind) {
      'task' => task(id),
      'habit' => habit(id),
      'meal' => meal(id),
      'transaction' => transaction(id),
      'category' => category(id),
      'bill' => bill(id),
      'event' => event(id),
      'suggestion' => suggestion(id),
      'memory' => memoryFact(id),
      'memoryProposal' => memoryProposal(id),
      'wish' => wish(id),
      'wishEntry' => wishEntry(id),
      'setting' => setting(id),
      'group' => group(id),
      _ => Future.value(null),
    };
  }
}
