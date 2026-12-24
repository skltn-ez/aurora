/// Puts an exported copy back: reads the JSON made by `ExportService`, checks
/// it, then replaces every row in one transaction.
library;

import 'dart:convert';

import 'aurora_database.dart';
import 'settings_keys.dart';
import 'export.dart';

/// Why a file cannot be restored.
enum RestoreProblem {
  /// Not an Aurora copy: not JSON, or its `app` is not `aurora`.
  notAurora,

  /// Made by a newer app than this one; this code cannot read it.
  newerVersion,

  /// An Aurora copy whose rows could not be read, or that would not fit the
  /// database as it is.
  damaged,
}

/// Thrown by [RestoreService] when a copy cannot be restored. Nothing has been
/// written when this is thrown.
class RestoreException implements Exception {
  const RestoreException(this.problem);

  final RestoreProblem problem;

  @override
  String toString() => 'RestoreException(${problem.name})';
}

/// What a copy holds, for showing before the user confirms. Nothing is written
/// when this is made.
class RestorePreview {
  const RestorePreview({
    required this.exportedAtUtc,
    required this.tasks,
    required this.habits,
    required this.meals,
    required this.transactions,
  });

  /// When the copy was exported; null if it did not say.
  final DateTime? exportedAtUtc;
  final int tasks;
  final int habits;
  final int meals;
  final int transactions;
}

/// Replaces the database with the rows of an exported copy.
class RestoreService {
  RestoreService(this.db);

  final AuroraDatabase db;

  /// Check [json] and count its rows. Writes nothing; throws
  /// [RestoreException] when the copy cannot be restored.
  RestorePreview preview(String json) {
    final copy = _read(json);
    return RestorePreview(
      exportedAtUtc: copy.exportedAtUtc,
      tasks: copy.tasks.length,
      habits: copy.habits.length,
      meals: copy.meals.length,
      transactions: copy.transactions.length,
    );
  }

  /// Replace every row with the rows in [json]. The whole change is one
  /// transaction: if anything fails, the database is left exactly as it was.
  ///
  /// No change-log row is written for the restore itself; the file's own
  /// change log and targets are put back as they were.
  Future<void> restore(String json) async {
    // Everything is parsed first, so a bad row never reaches the database.
    final copy = _read(json);
    try {
      await db.transaction(() async => _write(copy));
    } on RestoreException {
      rethrow;
    } catch (_) {
      // A constraint or a duplicate id: the transaction rolled back.
      throw const RestoreException(RestoreProblem.damaged);
    }
  }

  /// Delete the current rows, then insert the file's. Calendar events are
  /// only cleared: the phone's calendar is read again.
  Future<void> _write(_Copy copy) async {
    // Children before parents.
    await db.delete(db.taskCompletions).go();
    await db.delete(db.habitEntries).go();
    await db.delete(db.habitSteps).go();
    await db.delete(db.habits).go();
    await db.delete(db.mealItems).go();
    await db.delete(db.meals).go();
    await db.delete(db.transactions).go();
    await db.delete(db.bills).go();
    await db.delete(db.calendarEvents).go();
    await db.delete(db.chatMessages).go();
    await db.delete(db.suggestions).go();
    await db.delete(db.memoryProposals).go();
    await db.delete(db.memoryFacts).go();
    await db.delete(db.wishEntries).go();
    await db.delete(db.wishes).go();
    await db.delete(db.changeTargets).go();
    await db.delete(db.changeLogs).go();
    await db.delete(db.tasks).go();
    await db.delete(db.taskGroups).go();
    // Settings and categories are only touched when the file has them, so an
    // older copy without those keys leaves the phone's rows alone.
    // Facts about this phone stay as they are: a copy made on another phone,
    // or before a reinstall, knows nothing about its permissions.
    if (copy.hasSettings) {
      await (db.delete(
        db.settings,
      )..where((s) => s.key.isNotIn(phoneOnlySettings))).go();
    }
    if (copy.hasCategories) await db.delete(db.categories).go();

    // Parents before children.
    for (final row in copy.settings) {
      if (phoneOnlySettings.contains(row.key)) continue;
      await db.into(db.settings).insert(row);
    }
    if (copy.hasSettings) await _carryReadAloud(copy);
    for (final row in copy.categories) {
      await db.into(db.categories).insert(row);
    }
    for (final row in copy.taskGroups) {
      await db.into(db.taskGroups).insert(row);
    }
    for (final row in copy.tasks) {
      await db.into(db.tasks).insert(row);
    }
    for (final row in copy.taskCompletions) {
      await db.into(db.taskCompletions).insert(row);
    }
    for (final row in copy.habits) {
      await db.into(db.habits).insert(row);
    }
    for (final row in copy.habitSteps) {
      await db.into(db.habitSteps).insert(row);
    }
    for (final row in copy.habitEntries) {
      await db.into(db.habitEntries).insert(row);
    }
    for (final row in copy.meals) {
      await db.into(db.meals).insert(row);
    }
    for (final row in copy.mealItems) {
      await db.into(db.mealItems).insert(row);
    }
    for (final row in copy.transactions) {
      await db.into(db.transactions).insert(row);
    }
    for (final row in copy.bills) {
      await db.into(db.bills).insert(row);
    }
    for (final row in copy.chatMessages) {
      await db.into(db.chatMessages).insert(row);
    }
    for (final row in copy.suggestions) {
      await db.into(db.suggestions).insert(row);
    }
    for (final row in copy.memoryFacts) {
      await db.into(db.memoryFacts).insert(row);
    }
    for (final row in copy.memoryProposals) {
      await db.into(db.memoryProposals).insert(row);
    }
    for (final row in copy.wishes) {
      await db.into(db.wishes).insert(row);
    }
    for (final row in copy.wishEntries) {
      await db.into(db.wishEntries).insert(row);
    }
    for (final row in copy.changeLogs) {
      await db.into(db.changeLogs).insert(row);
    }
    for (final row in copy.changeTargets) {
      await db.into(db.changeTargets).insert(row);
    }
  }

  /// An older backup has only the old "Read answers aloud" switch. If it was
  /// on, the restored phone keeps reading answers with the new "Always" mode.
  Future<void> _carryReadAloud(_Copy copy) async {
    if (copy.settings.any((row) => row.key == SettingKeys.readAloudWhen)) {
      return;
    }
    final bool hadOldSwitch = copy.settings.any(
      (row) => row.key == SettingKeys.readAloud && row.value == 'true',
    );
    if (!hadOldSwitch) return;
    await db
        .into(db.settings)
        .insert(
          const Setting(
            key: SettingKeys.readAloudWhen,
            type: 'string',
            value: 'always',
          ),
        );
  }

  /// Check the envelope and parse every row. Throws [RestoreException] and
  /// touches nothing.
  _Copy _read(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      // Not JSON at all.
      throw const RestoreException(RestoreProblem.notAurora);
    }
    if (decoded is! Map) throw const RestoreException(RestoreProblem.notAurora);
    final doc = decoded;
    if (doc['app'] != 'aurora') {
      throw const RestoreException(RestoreProblem.notAurora);
    }
    final version = doc['version'];
    if (version is! int) throw const RestoreException(RestoreProblem.damaged);
    if (version > ExportService.version) {
      throw const RestoreException(RestoreProblem.newerVersion);
    }

    final data = doc['data'];
    if (data is! Map) throw const RestoreException(RestoreProblem.damaged);

    return _Copy(
      exportedAtUtc: _exportedAt(doc),
      hasSettings: data.containsKey('settings'),
      hasCategories: data.containsKey('categories'),
      settings: _rows(data, 'settings', Setting.fromJson),
      categories: _rows(data, 'categories', Category.fromJson),
      taskGroups: _rows(data, 'taskGroups', TaskGroup.fromJson),
      tasks: _rows(data, 'tasks', Task.fromJson),
      taskCompletions: _rows(data, 'taskCompletions', TaskCompletion.fromJson),
      habits: _rows(data, 'habits', _habitFromJson),
      habitSteps: _rows(data, 'habitSteps', HabitStep.fromJson),
      habitEntries: _rows(data, 'habitEntries', HabitEntry.fromJson),
      meals: _rows(data, 'meals', Meal.fromJson),
      mealItems: _rows(data, 'mealItems', MealItem.fromJson),
      transactions: _rows(data, 'transactions', MoneyTransaction.fromJson),
      bills: _rows(data, 'bills', Bill.fromJson),
      // Parsed so a broken calendar row still counts as damaged, but never
      // written: the phone's calendar is read again.
      calendarEvents: _rows(data, 'calendarEvents', CalendarEvent.fromJson),
      chatMessages: _rows(data, 'chatMessages', ChatMessage.fromJson),
      suggestions: _rows(data, 'suggestions', Suggestion.fromJson),
      memoryFacts: _rows(data, 'memoryFacts', MemoryFact.fromJson),
      memoryProposals: _rows(data, 'memoryProposals', MemoryProposal.fromJson),
      wishes: _rows(data, 'wishes', Wish.fromJson),
      wishEntries: _rows(data, 'wishEntries', WishEntry.fromJson),
      // The export names this table `changeLog` (singular); it is the
      // `changeLogs` table.
      changeLogs: _rows(data, 'changeLog', ChangeLog.fromJson),
      changeTargets: _rows(data, 'changeTargets', ChangeTarget.fromJson),
    );
  }

  /// The export time, when the copy carries a readable one.
  DateTime? _exportedAt(Map<Object?, Object?> doc) {
    final raw = doc['exportedAtUtc'];
    if (raw == null) return null;
    if (raw is! String) throw const RestoreException(RestoreProblem.damaged);
    return DateTime.tryParse(raw)?.toUtc();
  }

  /// A habit row, with the defaults filled in when an older copy does not
  /// carry the schema 4 columns (`note`, `atMost`, `gapNudge`).
  Habit _habitFromJson(Map<String, dynamic> json) {
    if (json.containsKey('note') &&
        json.containsKey('atMost') &&
        json.containsKey('gapNudge')) {
      return Habit.fromJson(json);
    }
    return Habit.fromJson(<String, dynamic>{
      ...json,
      'note': json['note'] ?? '',
      'atMost': json['atMost'] ?? false,
      'gapNudge': json['gapNudge'] ?? true,
    });
  }

  /// One table's rows. A missing key is an empty table (an older copy);
  /// anything else that cannot be read is damaged.
  List<T> _rows<T>(
    Map<Object?, Object?> data,
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (!data.containsKey(key)) return <T>[];
    final raw = data[key];
    if (raw is! List) throw const RestoreException(RestoreProblem.damaged);
    final rows = <T>[];
    for (final item in raw) {
      if (item is! Map) throw const RestoreException(RestoreProblem.damaged);
      try {
        rows.add(fromJson(item.cast<String, dynamic>()));
      } catch (_) {
        throw const RestoreException(RestoreProblem.damaged);
      }
    }
    return rows;
  }
}

/// A parsed copy. Built before the database is touched.
class _Copy {
  _Copy({
    required this.exportedAtUtc,
    required this.hasSettings,
    required this.hasCategories,
    required this.settings,
    required this.categories,
    required this.taskGroups,
    required this.tasks,
    required this.taskCompletions,
    required this.habits,
    required this.habitSteps,
    required this.habitEntries,
    required this.meals,
    required this.mealItems,
    required this.transactions,
    required this.bills,
    required this.calendarEvents,
    required this.chatMessages,
    required this.suggestions,
    required this.memoryFacts,
    required this.memoryProposals,
    required this.wishes,
    required this.wishEntries,
    required this.changeLogs,
    required this.changeTargets,
  });

  final DateTime? exportedAtUtc;

  /// Whether the file carried the key. Missing means "leave the current rows
  /// alone" for these two tables only.
  final bool hasSettings;
  final bool hasCategories;

  final List<Setting> settings;
  final List<Category> categories;
  final List<TaskGroup> taskGroups;
  final List<Task> tasks;
  final List<TaskCompletion> taskCompletions;
  final List<Habit> habits;
  final List<HabitStep> habitSteps;
  final List<HabitEntry> habitEntries;
  final List<Meal> meals;
  final List<MealItem> mealItems;
  final List<MoneyTransaction> transactions;
  final List<Bill> bills;
  final List<CalendarEvent> calendarEvents;
  final List<ChatMessage> chatMessages;
  final List<Suggestion> suggestions;
  final List<MemoryFact> memoryFacts;
  final List<MemoryProposal> memoryProposals;
  final List<Wish> wishes;
  final List<WishEntry> wishEntries;
  final List<ChangeLog> changeLogs;
  final List<ChangeTarget> changeTargets;
}
