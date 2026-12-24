/// Aurora's drift database: schema version 2, foreign keys on, repositories
/// in `lib/data/repositories/` on top.
library;

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:drift/native.dart';

import 'defaults.dart';
import 'settings_keys.dart';
import 'tables.dart';

part 'aurora_database.g.dart';

@DriftDatabase(
  tables: [
    TaskGroups,
    Tasks,
    TaskCompletions,
    Habits,
    HabitSteps,
    HabitEntries,
    Meals,
    MealItems,
    Categories,
    Transactions,
    Bills,
    CalendarEvents,
    ChatMessages,
    Suggestions,
    MemoryFacts,
    MemoryProposals,
    Wishes,
    WishEntries,
    Settings,
    ChangeLogs,
    ChangeTargets,
  ],
)
class AuroraDatabase extends _$AuroraDatabase {
  /// [executor] is a drift [QueryExecutor]; use [NativeDatabase.memory()] in
  /// tests or [openAuroraDatabase] on device.
  AuroraDatabase(super.executor);

  /// In-memory database for tests.
  AuroraDatabase.memory() : super(NativeDatabase.memory());

  /// On-device database (drift_flutter picks the right sqlite for the
  /// platform and keeps it in the app's documents directory). Shared across
  /// isolates, so a notification button and the open app use one connection
  /// and the screens see its changes.
  factory AuroraDatabase.open() => AuroraDatabase(
    driftDatabase(
      name: 'aurora',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    ),
  );

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // First creation only: seed everything. Deleted built-in categories
      // must stay deleted, so later opens only top up settings.
      await ensureDefaults();
      await seedCategories();
    },
    onUpgrade: (m, from, to) async {
      // `from` is the old schema version. Steps only add, so saved data stays.
      if (from < 2) {
        await m.createTable(taskGroups);
        await m.addColumn(tasks, tasks.groupId);
      }
      if (from < 3) {
        await m.addColumn(habits, habits.reminderEveryMinutes);
        await m.addColumn(habits, habits.reminderUntilMinutes);
      }
      if (from < 4) {
        await m.addColumn(habits, habits.note);
        await m.addColumn(habits, habits.atMost);
        await m.addColumn(habits, habits.gapNudge);
      }
      if (from < 5) {
        await m.createTable(wishes);
        await m.createTable(wishEntries);
        await m.createIndex(wishEntriesWishIdx);
        await m.createIndex(wishEntriesMonthIdx);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Deleted rows (e.g. cleared memory) are zeroed over, not just
      // unlinked, so their text cannot be recovered from the file.
      await customStatement('PRAGMA secure_delete = ON');
      // Fill in any missing settings on every open; insertOrIgnore makes
      // this a no-op for rows the user already has.
      await ensureDefaults();
    },
  );

  /// Insert the default settings without touching anything else. Idempotent:
  /// existing rows win. Safe to run on every open.
  Future<void> ensureDefaults() async {
    await _carryReadAloudSetting();
    for (final entry in defaultSettings.entries) {
      await into(settings).insert(
        Setting(key: entry.key, type: entry.value.$1, value: entry.value.$2),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// Before the new default is seeded, turn an old "Read answers aloud" on
  /// into "Always" so people who had it on keep it.
  Future<void> _carryReadAloudSetting() async {
    final Setting? current = await (select(
      settings,
    )..where((s) => s.key.equals(SettingKeys.readAloudWhen))).getSingleOrNull();
    if (current != null) return;
    final Setting? old = await (select(
      settings,
    )..where((s) => s.key.equals(SettingKeys.readAloud))).getSingleOrNull();
    if (old == null || old.value != 'true') return;
    await into(settings).insert(
      const Setting(
        key: SettingKeys.readAloudWhen,
        type: 'string',
        value: 'always',
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// Insert the built-in categories. Only for first creation and
  /// [deleteEverything]: a category the user deleted must stay deleted.
  Future<void> seedCategories() async {
    for (final c in defaultCategories) {
      await into(categories).insert(
        Category(
          id: c.$1,
          name: c.$2,
          kind: c.$3,
          monthlyLimitMinor: c.$4,
          builtin: true,
          position: defaultCategories.indexOf(c),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// Delete every row in every table, then reseed the defaults. Used by
  /// "Delete everything" in settings. No change-log row is written: the log
  /// itself is cleared.
  Future<void> deleteEverything() => transaction(() async {
    // Children first so foreign keys never get in the way.
    await delete(taskCompletions).go();
    await delete(habitEntries).go();
    await delete(habitSteps).go();
    await delete(habits).go();
    await delete(mealItems).go();
    await delete(meals).go();
    await delete(transactions).go();
    await delete(bills).go();
    await delete(calendarEvents).go();
    await delete(chatMessages).go();
    await delete(suggestions).go();
    await delete(memoryProposals).go();
    await delete(memoryFacts).go();
    await delete(wishEntries).go();
    await delete(wishes).go();
    await delete(changeTargets).go();
    await delete(changeLogs).go();
    await delete(tasks).go();
    await delete(taskGroups).go();
    await delete(categories).go();
    await delete(settings).go();
    await ensureDefaults();
    await seedCategories();
  });
}
