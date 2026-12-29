/// Aurora's drift database: schema version 9, foreign keys on, repositories
/// in `lib/data/repositories/` on top.
library;

import 'package:drift/drift.dart';

import 'defaults.dart';
import 'open_device.dart' if (dart.library.js_interop) 'open_browser.dart';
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
    SyncMarks,
    SyncState,
  ],
)
class AuroraDatabase extends _$AuroraDatabase {
  /// [executor] is a drift [QueryExecutor]; use [AuroraDatabase.memory] in
  /// tests or [openAuroraDatabase] on device.
  AuroraDatabase(super.executor);

  /// In-memory database for tests.
  AuroraDatabase.memory() : super(openInMemory());

  /// On-device database (drift_flutter picks the right sqlite for the
  /// platform and keeps it in the app's documents directory). Shared across
  /// isolates, so a notification button and the open app use one connection
  /// and the screens see its changes.
  factory AuroraDatabase.open() => AuroraDatabase(openOnDevice());

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await ensureSyncState();
      await ensureSyncTriggers();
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
      if (from < 6) {
        if (!await _hasTable('sync_marks')) {
          await m.createTable(syncMarks);
        }
        if (!await _hasTable('sync_state')) {
          await m.createTable(syncState);
        }
        await ensureSyncState();
        await ensureSyncTriggers();
      }
      if (from == 6) {
        await m.addColumn(syncMarks, syncMarks.seen);
      }
      if (from == 6 || from == 7) {
        // Read the online copy from its start once, to learn the newest
        // version of every row. What is here already is not changed by that.
        // Version 7 did this too, but learned nothing about unchanged rows.
        await customStatement('UPDATE sync_state SET applying = 1');
        await customStatement(
          "UPDATE settings SET value = substr(value, 1, instr(value, ':')) "
          "|| '0' WHERE key = 'online.cursor' AND instr(value, ':') > 0",
        );
        await customStatement('UPDATE sync_state SET applying = 0');
      }
      if (from < 9) {
        for (final column in <GeneratedColumn>[
          calendarEvents.location,
          calendarEvents.ownLocation,
          calendarEvents.ownLocationAll,
        ]) {
          if (!await _hasColumn('calendar_events', column.name)) {
            await m.addColumn(calendarEvents, column);
          }
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Deleted rows (e.g. cleared memory) are zeroed over, not just
      // unlinked, so their text cannot be recovered from the file.
      await customStatement('PRAGMA secure_delete = ON');
      await dropForeignParts();
      // Keep the trigger set in step with the drift table list.
      await ensureSyncTriggers();
      // Fill in any missing settings on every open; insertOrIgnore makes
      // this a no-op for rows the user already has.
      await ensureDefaults();
    },
  );

  /// The two online tables and the followed tables that are not online.
  static const Set<String> _notFollowedTables = <String>{
    'sync_marks',
    'sync_state',
    'change_targets',
  };

  /// Milliseconds of the device clock plus the offset learned from the
  /// server's `now`.
  static const String _nowMsSql =
      "(CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER) + "
      "COALESCE((SELECT CAST(value AS INTEGER) FROM settings "
      "WHERE key = 'online.clockOffset'), 0))";

  /// The stamp the next change gets: max(now, last_stamp + 1).
  static String get _nextStampSql =>
      'MAX($_nowMsSql, COALESCE((SELECT last_stamp FROM sync_state '
      'WHERE id = 1), 0) + 1)';

  /// Make sure the single sync_state row exists.
  Future<void> ensureSyncState() async {
    await customStatement(
      'INSERT OR IGNORE INTO sync_state (id, following, applying, last_stamp) '
      'VALUES (1, 0, 0, 0)',
    );
  }

  /// Remove everything in the database file that is not Aurora's own, such as
  /// a trigger that a connected computer left behind to go on working later.
  Future<void> dropForeignParts() async {
    final own = <String>{
      for (final entity in allSchemaEntities) entity.entityName.toLowerCase(),
      // Android's own table, which it makes in every database it opens.
      'android_metadata',
    };
    final triggers = <String>{
      for (final name in _syncTriggers().keys) name.toLowerCase(),
    };
    final rows = await customSelect(
      'SELECT type, name FROM sqlite_master '
      "WHERE name NOT LIKE 'sqlite\\_%' ESCAPE '\\'",
    ).get();
    // Triggers and views first: they may stand on a foreign table.
    const order = <String>['trigger', 'view', 'index', 'table'];
    for (final type in order) {
      for (final row in rows) {
        if (row.read<String>('type') != type) continue;
        final name = row.read<String>('name');
        final known = type == 'trigger' ? triggers : own;
        if (known.contains(name.toLowerCase())) continue;
        final quoted = '"${name.replaceAll('"', '""')}"';
        try {
          await customStatement('DROP ${type.toUpperCase()} IF EXISTS $quoted');
        } catch (_) {
          // Such as a part of a virtual table, which goes with that table.
          // Aurora must open all the same.
        }
      }
    }
  }

  Future<bool> _hasTable(String name) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: <Variable>[Variable<String>(name)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect(
      'SELECT name FROM pragma_table_info(?) WHERE name = ?',
      variables: <Variable>[Variable<String>(table), Variable<String>(column)],
    ).get();
    return rows.isNotEmpty;
  }

  /// Rebuild the after-insert, after-update and after-delete triggers from
  /// the drift table list. Every followed table gets one of each, so a new
  /// table or column needs no hand-written SQL. Nothing is marked while
  /// following is off or while a sync is applying rows.
  Map<String, String> _syncTriggers() {
    final expected = <String, String>{};
    for (final TableInfo<Table, dynamic> table in allTables) {
      final String tbl = table.actualTableName;
      if (_notFollowedTables.contains(tbl)) continue;
      final List<GeneratedColumn> keys = table.$primaryKey.toList();
      if (keys.isEmpty) continue;
      final String newPk =
          'json_array(${keys.map((c) => 'NEW."${c.$name}"').join(', ')})';
      final String oldPk =
          'json_array(${keys.map((c) => 'OLD."${c.$name}"').join(', ')})';
      const String when =
          '(SELECT following FROM sync_state WHERE id = 1) = 1 AND '
          '(SELECT applying FROM sync_state WHERE id = 1) = 0';
      for (final (suffix, event, pk) in [
        ('ins', 'INSERT', newPk),
        ('upd', 'UPDATE', newPk),
        ('del', 'DELETE', oldPk),
      ]) {
        final String name = 'sync_${tbl}_$suffix';
        expected[name] =
            'CREATE TRIGGER $name AFTER $event ON "$tbl" WHEN $when '
            'BEGIN '
            'INSERT INTO sync_marks (tbl, pk, stamp, dirty, sent) '
            "VALUES ('$tbl', $pk, $_nextStampSql, 1, NULL) "
            'ON CONFLICT (tbl, pk) DO UPDATE SET '
            'stamp = excluded.stamp, dirty = 1; '
            'UPDATE sync_state SET last_stamp = MAX(last_stamp, '
            '(SELECT stamp FROM sync_marks WHERE tbl = \'$tbl\' '
            'AND pk = $pk)) WHERE id = 1; '
            'END';
      }
    }
    return expected;
  }

  Future<void> ensureSyncTriggers() async {
    final expected = _syncTriggers();

    final rows = await customSelect(
      "SELECT name, sql FROM sqlite_master WHERE type = 'trigger' "
      "AND name LIKE 'sync\\_%' ESCAPE '\\'",
    ).get();
    final have = <String, String>{
      for (final row in rows)
        row.read<String>('name'): row.readNullable<String>('sql') ?? '',
    };
    var upToDate = have.length == expected.length;
    if (upToDate) {
      for (final entry in expected.entries) {
        if (have[entry.key] != entry.value) {
          upToDate = false;
          break;
        }
      }
    }
    if (upToDate) return;

    // One transaction for all of them: one schema write, also on a slow
    // disk. The triggers are replaced as a set so none can be left behind.
    // Each statement is separate, so the same code runs on the web.
    await customStatement('BEGIN IMMEDIATE');
    try {
      for (final entry in expected.entries) {
        await customStatement('DROP TRIGGER IF EXISTS ${entry.key}');
        await customStatement(entry.value);
      }
      await customStatement('COMMIT');
    } catch (_) {
      await customStatement('ROLLBACK');
      rethrow;
    }
  }

  /// Insert the default settings without touching anything else. Idempotent:
  /// existing rows win. Safe to run on every open.
  Future<void> ensureDefaults() async {
    await _carryReadAloudSetting();
    await batch((b) {
      for (final entry in defaultSettings.entries) {
        b.insert(
          settings,
          Setting(key: entry.key, type: entry.value.$1, value: entry.value.$2),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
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
    await batch((b) {
      for (var i = 0; i < defaultCategories.length; i++) {
        final c = defaultCategories[i];
        b.insert(
          categories,
          Category(
            id: c.$1,
            name: c.$2,
            kind: c.$3,
            monthlyLimitMinor: c.$4,
            builtin: true,
            position: i,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  /// Delete every row in every table, then reseed the defaults. Used by
  /// "Delete everything" in settings. No change-log row is written: the log
  /// itself is cleared. While nothing goes online, the old marks go too: they
  /// would delete the same things online if this phone ever joined again.
  Future<void> deleteEverything() => transaction(() async {
    await customStatement(
      'DELETE FROM sync_marks WHERE NOT EXISTS '
      '(SELECT 1 FROM sync_state WHERE following = 1)',
    );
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
