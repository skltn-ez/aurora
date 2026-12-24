// Schema 6: every change to a followed table writes a sync mark, unless
// following is off or a sync is applying rows. Also the export and restore
// rules around the two sync tables.
import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/rows.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<void> _setState(
  AuroraDatabase db, {
  bool? following,
  bool? applying,
}) async {
  final row = await db.select(db.syncState).getSingle();
  await db
      .update(db.syncState)
      .write(
        SyncStateRow(
          id: 1,
          following: following ?? row.following,
          applying: applying ?? row.applying,
          lastStamp: row.lastStamp,
        ),
      );
}

Future<SyncMark?> _mark(
  AuroraDatabase db,
  String table,
  List<Object?> pk,
) async {
  final rows = await (db.select(
    db.syncMarks,
  )..where((m) => m.tbl.equals(table) & m.pk.equals(encodePk(pk)))).get();
  return rows.isEmpty ? null : rows.single;
}

/// Insert valid sample rows in every followed table, pointing children at
/// the parent rows so the foreign keys hold.
class Sample {
  Sample(this.db, this.schema);

  final AuroraDatabase db;
  final SyncSchema schema;
  final Map<String, List<Map<String, Object?>>> rows =
      <String, List<Map<String, Object?>>>{};

  Future<Map<String, Object?>> insert(String name, {int n = 1}) async {
    final table = schema[name]!;
    final row = <String, Object?>{};
    for (final column in table.columns) {
      final fk = table.references
          .where((reference) => reference.column == column)
          .firstOrNull;
      if (fk != null) {
        row[column] = (rows[fk.parent] ?? const [])
            .map((parent) => parent[fk.parentColumn])
            .firstOrNull;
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
    await writeRow(db, schema, name, row);
    (rows[name] ??= <Map<String, Object?>>[]).add(row);
    return row;
  }

  Future<void> insertAll() async {
    for (final table in schema.tables) {
      await insert(table.name);
    }
  }
}

Future<void> _deleteRow(
  AuroraDatabase db,
  SyncTable table,
  Map<String, Object?> row,
) async {
  final where = table.primaryKey.map((k) => '"$k" = ?').join(' AND ');
  await db.customUpdate(
    'DELETE FROM "${table.name}" WHERE $where',
    variables: [for (final k in table.primaryKey) Variable<Object>(row[k]!)],
    updates: {table.info},
  );
}

void main() {
  test('every followed table marks insert, update and delete', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    final sample = Sample(db, schema);
    await _setState(db, following: true);

    expect(
      schema.tables.map((t) => t.name).toSet(),
      containsAll(<String>[
        'tasks',
        'habits',
        'meals',
        'categories',
        'transactions',
        'bills',
        'wishes',
        'settings',
        'change_logs',
      ]),
    );
    expect(schema.tables.map((t) => t.name), isNot(contains('change_targets')));

    // Insert, parents first.
    for (final table in schema.tables) {
      final row = await sample.insert(table.name);
      final pk = primaryKeyOf(table, row);
      final mark = await _mark(db, table.name, pk);
      expect(mark, isNotNull, reason: 'insert mark for ${table.name}');
      expect(mark!.dirty, isTrue);
      expect(mark.stamp, greaterThan(0));
    }

    // Update.
    for (final table in schema.tables) {
      final row = sample.rows[table.name]!.first;
      final pk = primaryKeyOf(table, row);
      final before = (await _mark(db, table.name, pk))!.stamp;
      final fkColumns = table.references
          .map((reference) => reference.column)
          .toSet();
      final column = table.columns
          .where((c) => !table.primaryKey.contains(c) && !fkColumns.contains(c))
          .first;
      final value = row[column];
      final next = switch (value) {
        bool b => !b,
        int i => i + 1,
        double d => d + 1,
        String s => '${s}x',
        _ => 1,
      };
      await db.customUpdate(
        'UPDATE "${table.name}" SET "$column" = ? WHERE '
        '${table.primaryKey.map((k) => '"$k" = ?').join(' AND ')}',
        variables: <Variable>[
          Variable<Object>(next),
          for (final k in table.primaryKey) Variable<Object>(row[k]!),
        ],
        updates: {table.info},
      );
      final mark = (await _mark(db, table.name, pk))!;
      expect(mark.dirty, isTrue, reason: 'update mark for ${table.name}');
      expect(mark.stamp, greaterThan(before), reason: 'update stamp');
    }

    // Delete, children first.
    for (final table in schema.tables.reversed) {
      final row = sample.rows[table.name]!.first;
      final pk = primaryKeyOf(table, row);
      final before = (await _mark(db, table.name, pk))!.stamp;
      await _deleteRow(db, table, row);
      final mark = (await _mark(db, table.name, pk))!;
      expect(mark.dirty, isTrue, reason: 'delete mark for ${table.name}');
      expect(mark.stamp, greaterThan(before), reason: 'delete stamp');
      expect(await readRow(db, schema, table.name, pk), isNull);
    }
  });

  test(
    'nothing is marked when following is off or a sync is applying',
    () async {
      final db = AuroraDatabase.memory();
      addTearDown(db.close);
      final schema = await SyncSchema.load(db);

      Future<int> markCount() async =>
          (await db.select(db.syncMarks).get()).length;

      // Following off.
      await _setState(db, following: false);
      final task = await db
          .into(db.tasks)
          .insertReturning(
            TasksCompanion.insert(
              id: 't1',
              title: 'One',
              day: '2026-12-24',
              createdAtUtc: '2026-12-24T00:00:00Z',
              updatedAtUtc: '2026-12-24T00:00:00Z',
            ),
          );
      await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
        const TasksCompanion(title: Value('Two')),
      );
      await (db.delete(db.tasks)..where((t) => t.id.equals(task.id))).go();
      expect(await markCount(), 0);

      // Following on but applying.
      await _setState(db, following: true, applying: true);
      final task2 = await db
          .into(db.tasks)
          .insertReturning(
            TasksCompanion.insert(
              id: 't2',
              title: 'One',
              day: '2026-12-24',
              createdAtUtc: '2026-12-24T00:00:00Z',
              updatedAtUtc: '2026-12-24T00:00:00Z',
            ),
          );
      await (db.delete(db.tasks)..where((t) => t.id.equals(task2.id))).go();
      expect(await markCount(), 0);

      // Following on, applying off: a mark appears.
      await _setState(db, applying: false);
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't3',
              title: 'Three',
              day: '2026-12-24',
              createdAtUtc: '2026-12-24T00:00:00Z',
              updatedAtUtc: '2026-12-24T00:00:00Z',
            ),
          );
      expect(await markCount(), 1);
      expect(schema.tables.firstWhere((t) => t.name == 'tasks').name, 'tasks');
    },
  );

  test('a cascade delete and a set null are marked', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    await _setState(db, following: true);

    Future<void> cascadeCase(String parent, String child, String column) async {
      final sample = Sample(db, schema);
      final p = await sample.insert(parent, n: 2);
      final c = await sample.insert(child, n: 2);
      final pTable = schema[parent]!;
      final cTable = schema[child]!;
      final pkChild = primaryKeyOf(cTable, c);
      final before = (await _mark(db, child, pkChild))!.stamp;
      await _deleteRow(db, pTable, p);
      final mark = (await _mark(db, child, pkChild))!;
      expect(mark.dirty, isTrue, reason: '$child cascade');
      expect(mark.stamp, greaterThan(before), reason: '$child cascade stamp');
      expect(await readRow(db, schema, child, pkChild), isNull);
      expect(column, isNotEmpty);
    }

    await cascadeCase('tasks', 'task_completions', 'task_id');
    await cascadeCase('habits', 'habit_steps', 'habit_id');
    await cascadeCase('habits', 'habit_entries', 'habit_id');
    await cascadeCase('meals', 'meal_items', 'meal_id');
    await cascadeCase('wishes', 'wish_entries', 'wish_id');

    // bills.task_id becomes null when its task is deleted.
    final sample = Sample(db, schema);
    final task = await sample.insert('tasks', n: 9);
    final bill = await sample.insert('bills', n: 9);
    final billPk = primaryKeyOf(schema['bills']!, bill);
    expect(bill['task_id'], task['id']);
    await _deleteRow(db, schema['tasks']!, task);
    final after = (await readRow(db, schema, 'bills', billPk))!;
    expect(after['task_id'], isNull);
    final mark = (await _mark(db, 'bills', billPk))!;
    expect(mark.dirty, isTrue);
  });

  test('insert or replace marks the row and what it removed', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    await _setState(db, following: true);
    final sample = Sample(db, schema);
    final task = await sample.insert('tasks');
    final completion = await sample.insert('task_completions');
    final childPk = primaryKeyOf(schema['task_completions']!, completion);
    final childMark = (await _mark(db, 'task_completions', childPk))!.stamp;
    final taskPk = primaryKeyOf(schema['tasks']!, task);

    final columns = schema['tasks']!.columns.map((c) => '"$c"').join(', ');
    final marks = List.filled(schema['tasks']!.columns.length, '?').join(', ');
    await db.customUpdate(
      'INSERT OR REPLACE INTO tasks ($columns) VALUES ($marks)',
      variables: <Variable>[
        for (final column in schema['tasks']!.columns)
          Variable<Object>(task[column]!),
      ],
      updates: {schema['tasks']!.info},
    );

    expect((await _mark(db, 'tasks', taskPk))!.dirty, isTrue);
    // The replaced row cascaded the child away, and that removal is marked.
    expect(await readRow(db, schema, 'task_completions', childPk), isNull);
    final after = (await _mark(db, 'task_completions', childPk))!;
    expect(after.dirty, isTrue);
    expect(after.stamp, greaterThan(childMark));
  });

  test('a rolled back transaction leaves no mark', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    await _setState(db, following: true);
    try {
      await db.transaction(() async {
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: 't1',
                title: 'One',
                day: '2026-12-24',
                createdAtUtc: '2026-12-24T00:00:00Z',
                updatedAtUtc: '2026-12-24T00:00:00Z',
              ),
            );
        throw StateError('rollback');
      });
    } catch (_) {}
    expect(await db.select(db.tasks).get(), isEmpty);
    expect(await db.select(db.syncMarks).get(), isEmpty);
    expect((await db.select(db.syncState).getSingle()).lastStamp, 0);
  });

  test(
    'stamps never go backwards and follow the learned clock offset',
    () async {
      final db = AuroraDatabase.memory();
      addTearDown(db.close);
      await _setState(db, following: true);
      // A stamp far in the future: the next one is one more.
      await db.customStatement(
        'UPDATE sync_state SET last_stamp = 9000000000000 WHERE id = 1',
      );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't1',
              title: 'One',
              day: '2026-12-24',
              createdAtUtc: '2026-12-24T00:00:00Z',
              updatedAtUtc: '2026-12-24T00:00:00Z',
            ),
          );
      final mark = await db.select(db.syncMarks).getSingle();
      expect(mark.stamp, 9000000000001);
      expect(
        (await db.select(db.syncState).getSingle()).lastStamp,
        9000000000001,
      );

      // A learned offset shifts the device clock used by the trigger.
      await db.customStatement(
        "INSERT INTO settings (key, type, value) VALUES "
        "('online.clockOffset', 'int', '-9000000000000') "
        'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
      );
      await db.customStatement(
        'UPDATE sync_state SET last_stamp = 0 WHERE id = 1',
      );
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              id: 't2',
              title: 'Two',
              day: '2026-12-24',
              createdAtUtc: '2026-12-24T00:00:00Z',
              updatedAtUtc: '2026-12-24T00:00:00Z',
            ),
          );
      final marks = await db.select(db.syncMarks).get();
      final second = marks.firstWhere((m) => m.dirty && m.pk.contains('t2'));
      expect(second.stamp, lessThan(9000000000000));
      expect(second.stamp, greaterThan(0));
    },
  );

  test('the export leaves out sync_marks and sync_state', () async {
    final env = Env(now: DateTime.utc(2026, 12, 24, 9));
    addTearDown(env.close);
    await _setState(env.db, following: true);
    await env.tasks.createTask(
      title: 'One',
      day: '2026-12-24',
      timeMinutes: null,
    );
    final json = await env.export.exportJson();
    final data =
        (jsonDecode(json) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data.keys, isNot(contains('syncMarks')));
    expect(data.keys, isNot(contains('syncState')));
    expect(json, isNot(contains('sync_marks')));
    expect(json, isNot(contains('"stamp"')));
  });

  test('restore while following marks changes, deletions included', () async {
    final env = Env(now: DateTime.utc(2026, 12, 24, 9));
    addTearDown(env.close);
    await _setState(env.db, following: true);
    final task = await env.tasks.createTask(
      title: 'Keep me',
      day: '2026-12-24',
      timeMinutes: null,
    );
    final copy = await env.export.exportJson();
    final gone = await env.tasks.createTask(
      title: 'Drop me',
      day: '2026-12-24',
      timeMinutes: null,
    );
    await env.db.customStatement('UPDATE sync_marks SET dirty = 0');

    final RestorePreview preview = RestoreService(env.db).preview(copy);
    expect(preview.tasks, 1);
    await RestoreService(env.db).restore(copy);
    expect(await env.db.select(env.db.tasks).get(), hasLength(1));
    expect((await env.db.select(env.db.tasks).getSingle()).id, task.id);

    // The removed task is marked as a deletion.
    final goneMarks =
        await (env.db.select(env.db.syncMarks)..where(
              (m) => m.tbl.equals('tasks') & m.pk.equals(encodePk([gone.id])),
            ))
            .get();
    expect(goneMarks.single.dirty, isTrue);
    final keptMarks =
        await (env.db.select(env.db.syncMarks)..where(
              (m) => m.tbl.equals('tasks') & m.pk.equals(encodePk([task.id])),
            ))
            .get();
    expect(keptMarks.single.dirty, isTrue);
  });

  test('deleteEverything while following marks the deletions', () async {
    final env = Env(now: DateTime.utc(2026, 12, 24, 9));
    addTearDown(env.close);
    await _setState(env.db, following: true);
    final task = await env.tasks.createTask(
      title: 'Gone soon',
      day: '2026-12-24',
      timeMinutes: null,
    );
    await env.db.customStatement('UPDATE sync_marks SET dirty = 0');
    await env.db.deleteEverything();

    final marks =
        await (env.db.select(env.db.syncMarks)..where(
              (m) => m.tbl.equals('tasks') & m.pk.equals(encodePk([task.id])),
            ))
            .get();
    expect(marks.single.dirty, isTrue);
    expect(await env.db.select(env.db.tasks).get(), isEmpty);
    // The sync state survived the wipe.
    expect(
      (await env.db.select(env.db.syncState).getSingle()).following,
      isTrue,
    );
  });

  test('a second row of a composite key is its own row', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final schema = await SyncSchema.load(db);
    await _setState(db, following: true);
    final sample = Sample(db, schema);
    final task = await sample.insert('tasks');
    // Write one habit step, then another position for the same habit.
    final habit = await sample.insert('habits');
    await sample.insert('habit_steps', n: 1);
    final second = <String, Object?>{
      'habit_id': habit['id'],
      'position': 2,
      'body': 'Second',
    };
    await writeRow(db, schema, 'habit_steps', second);
    final pk = primaryKeyOf(schema['habit_steps']!, second);
    final mark = await _mark(db, 'habit_steps', pk);
    expect(mark, isNotNull);
    expect(mark!.dirty, isTrue);
    expect(task, isNotEmpty);
  });
}
