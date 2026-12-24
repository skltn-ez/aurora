/// Versioned JSON export of all user data, and full deletion.
library;

import 'dart:convert';

import 'aurora_database.dart';
import 'time.dart';

/// Exports every table as JSON. API keys are never in the database, so they
/// cannot appear here.
class ExportService {
  ExportService(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  static const version = 1;

  /// All user data as a versioned JSON document.
  Future<String> exportJson() async {
    final data = <String, Object?>{
      'settings': await db.select(db.settings).get(),
      'categories': await db.select(db.categories).get(),
      'taskGroups': await db.select(db.taskGroups).get(),
      'tasks': await db.select(db.tasks).get(),
      'taskCompletions': await db.select(db.taskCompletions).get(),
      'habits': await db.select(db.habits).get(),
      'habitSteps': await db.select(db.habitSteps).get(),
      'habitEntries': await db.select(db.habitEntries).get(),
      'meals': await db.select(db.meals).get(),
      'mealItems': await db.select(db.mealItems).get(),
      'transactions': await db.select(db.transactions).get(),
      'bills': await db.select(db.bills).get(),
      'calendarEvents': await db.select(db.calendarEvents).get(),
      'chatMessages': await db.select(db.chatMessages).get(),
      'suggestions': await db.select(db.suggestions).get(),
      'memoryFacts': await db.select(db.memoryFacts).get(),
      'memoryProposals': await db.select(db.memoryProposals).get(),
      'wishes': await db.select(db.wishes).get(),
      'wishEntries': await db.select(db.wishEntries).get(),
      'changeLog': await db.select(db.changeLogs).get(),
      'changeTargets': await db.select(db.changeTargets).get(),
    };
    final doc = <String, Object?>{
      'app': 'aurora',
      'version': version,
      'exportedAtUtc': ctx.clock().toUtc().toIso8601String(),
      'data': _rowsToJson(data),
    };
    // Compact, not pretty-printed: the change log carries a snapshot per
    // change, so indentation would multiply the file size for no one.
    return jsonEncode(doc);
  }

  Map<String, Object?> _rowsToJson(Map<String, Object?> tables) => {
    for (final e in tables.entries)
      e.key: [
        for (final row in e.value as List)
          (row as dynamic).toJson() as Map<String, dynamic>,
      ],
  };
}
