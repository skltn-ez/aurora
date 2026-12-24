/// Aurora online: one row as a map of SQL column names, using the drift
/// table information. Also the list of settings that stay on one device.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/aurora_database.dart';
import '../../data/settings_keys.dart';

/// The two tables that describe syncing itself. Neither is a row online.
const Set<String> syncSystemTables = <String>{'sync_marks', 'sync_state'};

/// Rebuilt from the change log, never sent on its own.
const String changeTargetsTable = 'change_targets';

/// The tables whose rows travel.
bool isFollowedTable(String name) =>
    !syncSystemTables.contains(name) && name != changeTargetsTable;

/// Settings that describe this device and are never uploaded, in addition
/// to everything starting with `online` (see [isDeviceOnlySetting]).
///
/// `phoneOnlySettings` is the list restore already leaves on the phone.
const Set<String> deviceOnlySettingKeys = <String>{
  ...phoneOnlySettings,
  SettingKeys.timeZone,
  SettingKeys.computerLinkIdleOff,
  SettingKeys.updateAutoCheck,
  SettingKeys.updateWifiOnly,
  SettingKeys.readAloud,
  SettingKeys.readAloudWhen,
  SettingKeys.readAloudOwnVoice,
  SettingKeys.sendAfterSpeaking,
  SettingKeys.answerQuality,
  SettingKeys.keyFallback,
  SettingKeys.keepPhotos,
};

/// Settings that do travel between devices.
const Set<String> sharedSettingKeys = <String>{
  SettingKeys.kcalGoal,
  SettingKeys.proteinGoalG,
  SettingKeys.carbsGoalG,
  SettingKeys.fatGoalG,
  SettingKeys.defaultReminderMinutes,
  SettingKeys.reminderLeadMinutes,
  SettingKeys.snoozeMinutes,
  SettingKeys.quietHours,
  SettingKeys.quietFromMinutes,
  SettingKeys.quietToMinutes,
  SettingKeys.currency,
  SettingKeys.trackChanges,
  SettingKeys.suggestionsSchedule,
  SettingKeys.suggestionsFood,
  SettingKeys.suggestionsMoney,
  SettingKeys.suggestionsInsights,
  SettingKeys.askBeforeAdding,
  SettingKeys.habitView,
  SettingKeys.theme,
  SettingKeys.colourLook,
  SettingKeys.assistantFace,
  SettingKeys.playfulGreetings,
  SettingKeys.calendarSyncWay,
  SettingKeys.calendarHome,
  SettingKeys.calendarSyncBetween,
  SettingKeys.showWhatsNext,
  SettingKeys.useMemory,
  SettingKeys.noticePatterns,
  SettingKeys.userName,
  SettingKeys.knownFoodProducts,
};

/// Does a setting stay on the device that made it?
bool isDeviceOnlySetting(String key) =>
    key.startsWith('online') || deviceOnlySettingKeys.contains(key);

/// One foreign key from a followed table to another followed table, as
/// SQLite reports it in `PRAGMA foreign_key_list`.
final class SyncForeignKey {
  const SyncForeignKey({
    required this.child,
    required this.column,
    required this.parent,
    required this.parentColumn,
    required this.onDelete,
  });

  final String child;
  final String column;
  final String parent;
  final String parentColumn;

  /// `CASCADE`, `SET NULL`, `RESTRICT` or `NO ACTION`.
  final String onDelete;
}

/// One followed table.
final class SyncTable {
  SyncTable({
    required this.info,
    required this.name,
    required this.columns,
    required this.primaryKey,
    required this.types,
    required this.position,
  });

  final TableInfo<Table, dynamic> info;
  final String name;
  final List<String> columns;
  final List<String> primaryKey;
  final Map<String, DriftSqlType?> types;

  /// Index in the parent-before-child order.
  final int position;

  final List<SyncForeignKey> references = <SyncForeignKey>[];
  final List<SyncForeignKey> referencedBy = <SyncForeignKey>[];

  bool get isSettings => name == 'settings';
}

/// Every followed table and how they reference each other.
final class SyncSchema {
  SyncSchema._(this.tables);

  /// Parent before child.
  final List<SyncTable> tables;

  late final Map<String, SyncTable> byName = <String, SyncTable>{
    for (final table in tables) table.name: table,
  };

  static Future<SyncSchema> load(AuroraDatabase db) async {
    final Map<String, SyncTable> unsorted = <String, SyncTable>{};
    for (final TableInfo<Table, dynamic> info in db.allTables) {
      final name = info.actualTableName;
      if (!isFollowedTable(name)) continue;
      final columns = info.$columns.map((c) => c.$name).toList();
      final pk = info.$primaryKey.map((c) => c.$name).toList();
      unsorted[name] = SyncTable(
        info: info,
        name: name,
        columns: columns,
        primaryKey: pk,
        types: <String, DriftSqlType?>{
          for (final column in info.$columns)
            column.$name: column.driftSqlType is DriftSqlType
                ? column.driftSqlType as DriftSqlType
                : null,
        },
        position: 0,
      );
    }

    // Discover the foreign keys from SQLite itself, so the order follows the
    // drift table definitions without a second hand-written list.
    for (final table in unsorted.values) {
      final rows = await db
          .customSelect('PRAGMA foreign_key_list("${table.name}")')
          .get();
      for (final row in rows) {
        final parent = row.read<String>('table');
        if (!unsorted.containsKey(parent)) continue;
        final fk = SyncForeignKey(
          child: table.name,
          column: row.read<String>('from'),
          parent: parent,
          parentColumn: row.read<String>('to'),
          onDelete: row.read<String>('on_delete').toUpperCase(),
        );
        table.references.add(fk);
        unsorted[parent]!.referencedBy.add(fk);
      }
    }

    // Parents first.
    final ordered = <SyncTable>[];
    final done = <String>{};
    void visit(SyncTable table) {
      if (done.contains(table.name)) return;
      done.add(table.name);
      for (final fk in table.references) {
        visit(unsorted[fk.parent]!);
      }
      ordered.add(table);
    }

    for (final table in unsorted.values) {
      visit(table);
    }

    final result = <SyncTable>[];
    for (var i = 0; i < ordered.length; i++) {
      final table = ordered[i];
      result.add(
        SyncTable(
            info: table.info,
            name: table.name,
            columns: table.columns,
            primaryKey: table.primaryKey,
            types: table.types,
            position: i,
          )
          ..references.addAll(table.references)
          ..referencedBy.addAll(table.referencedBy),
      );
    }
    return SyncSchema._(result);
  }

  SyncTable? operator [](String name) => byName[name];

  static const String nowMsSql =
      "(CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER) + "
      "COALESCE((SELECT CAST(value AS INTEGER) FROM settings "
      "WHERE key = 'online.clockOffset'), 0))";

  static const String nextStampSql =
      'MAX($nowMsSql, COALESCE((SELECT last_stamp FROM sync_state '
      'WHERE id = 1), 0) + 1)';
}

/// The primary key values of a decoded row map.
List<Object?> primaryKeyOf(SyncTable table, Map<String, Object?> row) =>
    <Object?>[for (final column in table.primaryKey) row[column]];

String encodePk(List<Object?> primaryKey) => jsonEncode(primaryKey);

List<Object?> decodePk(String json) {
  final decoded = jsonDecode(json);
  return decoded is List ? List<Object?>.of(decoded) : <Object?>[];
}

Object? _fromSql(SyncTable table, String column, Object? raw) {
  if (raw == null) return null;
  if (table.types[column] == DriftSqlType.bool) {
    if (raw is num) return raw != 0;
    return raw;
  }
  return raw;
}

Object? _toSql(SyncTable table, String column, Object? value) {
  if (value == null) return null;
  if (table.types[column] == DriftSqlType.bool) {
    if (value is bool) return value ? 1 : 0;
    if (value is num) return value != 0 ? 1 : 0;
  }
  return value;
}

/// Read one row as `{SQL column: value}`, or null when it does not exist.
Future<Map<String, Object?>?> readRow(
  AuroraDatabase db,
  SyncSchema schema,
  String tableName,
  List<Object?> primaryKey,
) async {
  final table = schema[tableName];
  if (table == null) throw StateError('unknown table $tableName');
  final where = table.primaryKey.map((c) => '"$c" = ?').join(' AND ');
  final columns = table.columns.map((c) => '"$c"').join(', ');
  if (primaryKey.length != table.primaryKey.length) {
    throw StateError('wrong primary key for $tableName');
  }
  final row = await db
      .customSelect(
        'SELECT $columns FROM "$tableName" WHERE $where',
        variables: <Variable>[
          for (var i = 0; i < table.primaryKey.length; i++)
            Variable<Object>(_toSql(table, table.primaryKey[i], primaryKey[i])),
        ],
      )
      .getSingleOrNull();
  if (row == null) return null;
  return <String, Object?>{
    for (final column in table.columns)
      column: _fromSql(table, column, row.data[column]),
  };
}

/// Insert or update one row from `{SQL column: value}`. Only columns present
/// in [row] are written; missing ones keep their defaults or old values.
Future<void> writeRow(
  AuroraDatabase db,
  SyncSchema schema,
  String tableName,
  Map<String, Object?> row,
) async {
  final table = schema[tableName];
  if (table == null) throw StateError('unknown table $tableName');
  final names = table.columns.where(row.containsKey).toList();
  for (final key in table.primaryKey) {
    if (!names.contains(key)) {
      throw StateError('missing primary key $key for $tableName');
    }
  }
  final columns = names.map((c) => '"$c"').join(', ');
  final marks = List<String>.filled(names.length, '?').join(', ');
  final keyColumns = table.primaryKey.map((c) => '"$c"').join(', ');
  final updates = names
      .where((c) => !table.primaryKey.contains(c))
      .map((c) => '"$c" = excluded."$c"')
      .join(', ');
  final conflict = updates.isEmpty ? 'DO NOTHING' : 'DO UPDATE SET $updates';
  final sql =
      'INSERT INTO "$tableName" ($columns) VALUES ($marks) '
      'ON CONFLICT ($keyColumns) $conflict';
  await db.customInsert(
    sql,
    variables: <Variable>[
      for (final name in names)
        Variable<Object>(_toSql(table, name, row[name])),
    ],
    updates: {table.info},
  );
}

/// Delete one row by its primary key.
Future<void> deleteRow(
  AuroraDatabase db,
  SyncSchema schema,
  String tableName,
  List<Object?> primaryKey,
) async {
  final table = schema[tableName];
  if (table == null) throw StateError('unknown table $tableName');
  final where = table.primaryKey.map((c) => '"$c" = ?').join(' AND ');
  await db.customUpdate(
    'DELETE FROM "$tableName" WHERE $where',
    variables: <Variable>[
      for (var i = 0; i < table.primaryKey.length; i++)
        Variable<Object>(_toSql(table, table.primaryKey[i], primaryKey[i])),
    ],
    updates: {table.info},
  );
}

/// The key of a sync mark, for a setting row: does it stay on this device?
bool isDeviceOnlyMark(String tableName, String pkJson) {
  if (tableName != 'settings') return false;
  final key = decodePk(pkJson);
  return key.length == 1 &&
      key.first is String &&
      isDeviceOnlySetting(key.first! as String);
}

/// A raw SQL row, normalized to the shape [readRow] returns.
Map<String, Object?> sqlRow(SyncTable table, Map<String, Object?> data) => {
  for (final column in table.columns)
    column: _fromSql(table, column, data[column]),
};

/// Read several rows of one table by primary key, in as few queries as
/// possible. The result is keyed by [encodePk]; missing rows are absent.
Future<Map<String, Map<String, Object?>>> readRows(
  AuroraDatabase db,
  SyncSchema schema,
  String tableName,
  List<List<Object?>> primaryKeys,
) async {
  final table = schema[tableName];
  if (table == null) throw StateError('unknown table $tableName');
  final out = <String, Map<String, Object?>>{};
  if (primaryKeys.isEmpty) return out;
  final columns = table.columns.map((c) => '"$c"').join(', ');
  const page = 100;
  for (var start = 0; start < primaryKeys.length; start += page) {
    final end = start + page > primaryKeys.length
        ? primaryKeys.length
        : start + page;
    final chunk = primaryKeys.sublist(start, end);
    final where = StringBuffer();
    final variables = <Variable>[];
    if (table.primaryKey.length == 1) {
      final column = '"${table.primaryKey.first}"';
      where.write(
        '$column IN (${List<String>.filled(chunk.length, '?').join(', ')})',
      );
      for (final pk in chunk) {
        variables.add(
          Variable<Object>(_toSql(table, table.primaryKey.first, pk.first)),
        );
      }
    } else {
      for (var i = 0; i < chunk.length; i++) {
        if (i > 0) where.write(' OR ');
        where.write('(');
        for (var j = 0; j < table.primaryKey.length; j++) {
          if (j > 0) where.write(' AND ');
          where.write('"${table.primaryKey[j]}" = ?');
          variables.add(
            Variable<Object>(_toSql(table, table.primaryKey[j], chunk[i][j])),
          );
        }
        where.write(')');
      }
    }
    final rows = await db
        .customSelect(
          'SELECT $columns FROM "$tableName" WHERE $where',
          variables: variables,
        )
        .get();
    for (final row in rows) {
      final data = sqlRow(table, row.data);
      out[encodePk(primaryKeyOf(table, data))] = data;
    }
  }
  return out;
}
