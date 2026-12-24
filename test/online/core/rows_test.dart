// One row online is a map of SQL column names, read, written and deleted
// through the drift table information, for every followed table.
import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/rows.dart';
import 'package:drift/drift.dart' show DriftSqlType;
import 'package:flutter_test/flutter_test.dart';

Future<Map<String, Object?>> _sampleRow(
  SyncSchema schema,
  String name, {
  int n = 1,
  Map<String, Map<String, Object?>>? parents,
}) async {
  final table = schema[name]!;
  final row = <String, Object?>{};
  for (final column in table.columns) {
    final fk = table.references
        .where((reference) => reference.column == column)
        .firstOrNull;
    if (fk != null) {
      row[column] = parents?[fk.parent]?[fk.parentColumn];
      continue;
    }
    final type = table.types[column];
    if (table.primaryKey.contains(column)) {
      row[column] = type == DriftSqlType.int ? n : '${name}_$column$n';
    } else if (type == DriftSqlType.bool) {
      row[column] = false;
    } else if (type == DriftSqlType.int) {
      row[column] = 0;
    } else if (type == DriftSqlType.double) {
      row[column] = 0.0;
    } else {
      row[column] = '${name}_$column$n';
    }
  }
  return row;
}

void main() {
  test('the followed tables are every table but change_targets', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    final names = schema.tables.map((t) => t.name).toSet();
    expect(names, contains('tasks'));
    expect(names, contains('settings'));
    expect(names, contains('change_logs'));
    expect(names, isNot(contains('change_targets')));
    expect(names, isNot(contains('sync_marks')));
    expect(names, isNot(contains('sync_state')));
  });

  test('parents come before children', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    for (final table in schema.tables) {
      for (final fk in table.references) {
        expect(
          schema[fk.parent]!.position,
          lessThan(table.position),
          reason: '${fk.parent} before ${table.name}',
        );
      }
    }
    // The parent link was found from the drift table data, not a second list.
    final completions = schema['task_completions']!;
    expect(completions.references.single.parent, 'tasks');
    expect(completions.references.single.onDelete, 'CASCADE');
    final transactions = schema['transactions']!;
    expect(transactions.references.single.onDelete, 'RESTRICT');
  });

  test('every followed table writes, reads and deletes a map', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    final parents = <String, Map<String, Object?>>{};

    for (final table in schema.tables) {
      final row = await _sampleRow(schema, table.name, parents: parents);
      await writeRow(db, schema, table.name, row);
      parents[table.name] = row;
      final pk = primaryKeyOf(table, row);
      final read = await readRow(db, schema, table.name, pk);
      expect(read, isNotNull, reason: table.name);
      expect(read!.keys.toSet(), table.columns.toSet());
      expect(read, row, reason: 'round trip for ${table.name}');

      // Update one non-key, non-foreign-key column.
      final fkColumns = table.references.map((r) => r.column).toSet();
      final column = table.columns
          .where((c) => !table.primaryKey.contains(c) && !fkColumns.contains(c))
          .first;
      final changed = <String, Object?>{
        ...read,
        column: table.types[column] == DriftSqlType.bool ? true : 'changed',
      };
      await writeRow(db, schema, table.name, changed);
      final after = await readRow(db, schema, table.name, pk);
      expect(after![column], changed[column], reason: table.name);

      expect(decodePk(encodePk(pk)), pk);
    }

    for (final table in schema.tables.reversed) {
      final row = parents[table.name]!;
      final pk = primaryKeyOf(table, row);
      await deleteRow(db, schema, table.name, pk);
      expect(await readRow(db, schema, table.name, pk), isNull);
    }
  });
}
