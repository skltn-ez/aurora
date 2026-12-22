import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });

  tearDown(() => env.close());

  test('kGroupColors has the seven colours in order', () {
    expect(kGroupColors, const [
      ('Violet', 0xFF7B4FD9),
      ('Teal', 0xFF0E8A8A),
      ('Brick', 0xFFC2472D),
      ('Sky', 0xFF2E8BD8),
      ('Pink', 0xFFD6457A),
      ('Amber', 0xFFB87400),
      ('Olive', 0xFF6B7F1E),
    ]);
    for (final (_, color) in kGroupColors) {
      expect(color & 0xFF000000, 0xFF000000, reason: 'fully opaque');
    }
  });

  test(
    'create, list and watch groups ordered by position then createdAtUtc',
    () async {
      final g1 = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
      env.clock.advance(const Duration(minutes: 1));
      final g2 = await env.groups.createGroup(name: 'Work', color: 0xFF0E8A8A);

      final all = await env.groups.groups();
      expect(all.map((g) => g.id), [g1.id, g2.id]);
      expect(all.first.name, 'Study');
      expect(all.first.color, 0xFF7B4FD9);
      expect(all.first.createdAtUtc, isNotEmpty);

      final watched = await env.groups.watchGroups().first;
      expect(watched.map((g) => g.id), [g1.id, g2.id]);
    },
  );

  test('findByName ignores case and outer spaces', () async {
    await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    expect((await env.groups.findByName('study'))?.name, 'Study');
    expect((await env.groups.findByName('  STUDY  '))?.name, 'Study');
    expect(await env.groups.findByName('Work'), isNull);
    expect(await env.groups.findByName('   '), isNull);
  });

  test(
    'name validation: trim, length, duplicates, case rename allowed',
    () async {
      final g = await env.groups.createGroup(
        name: '  Study  ',
        color: 0xFF7B4FD9,
      );
      expect(g.name, 'Study');

      Future<GroupNameReason> reason(Future<void> Function() f) async {
        try {
          await f();
          fail('expected GroupNameProblem');
        } on GroupNameProblem catch (e) {
          return e.reason;
        }
      }

      expect(
        await reason(() => env.groups.createGroup(name: '', color: 0xFF0E8A8A)),
        GroupNameReason.empty,
      );
      expect(
        await reason(
          () => env.groups.createGroup(name: '   ', color: 0xFF0E8A8A),
        ),
        GroupNameReason.empty,
      );
      expect(
        await reason(
          () => env.groups.createGroup(
            name: '123456789012345678901',
            color: 0xFF0E8A8A,
          ),
        ),
        GroupNameReason.tooLong,
      );
      expect(
        await reason(
          () => env.groups.createGroup(name: 'study', color: 0xFF0E8A8A),
        ),
        GroupNameReason.taken,
      );

      // Renaming to own name in other capitals is allowed.
      final renamed = await env.groups.updateGroup(g.id, name: 'STUDY');
      expect(renamed.name, 'STUDY');

      // But renaming to another group's name is not.
      await env.groups.createGroup(name: 'Work', color: 0xFF0E8A8A);
      expect(
        await reason(() => env.groups.updateGroup(g.id, name: 'work')),
        GroupNameReason.taken,
      );
    },
  );

  test('invalid color throws ArgumentError', () async {
    await expectLater(
      () => env.groups.createGroup(name: 'Bad', color: 0xFF000000),
      throwsA(isA<ArgumentError>()),
    );
    final g = await env.groups.createGroup(name: 'Ok', color: 0xFF7B4FD9);
    await expectLater(
      () => env.groups.updateGroup(g.id, color: 0xFF000000),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('updateGroup changes fields and no-op writes no row', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final logsBefore = (await env.db.select(env.db.changeLogs).get()).length;

    final same = await env.groups.updateGroup(g.id, name: 'Study');
    expect(same.name, 'Study');
    final logsAfterNoop = (await env.db.select(env.db.changeLogs).get()).length;
    expect(logsAfterNoop, logsBefore);

    final updated = await env.groups.updateGroup(
      g.id,
      name: 'Learning',
      color: 0xFF0E8A8A,
    );
    expect(updated.name, 'Learning');
    expect(updated.color, 0xFF0E8A8A);

    final logs = await (env.db.select(
      env.db.changeLogs,
    )..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    expect(logs.first.kind, 'task');
    expect(logs.first.summary, 'Changed the Learning group');
  });

  test('nextColor picks first unused, else first', () async {
    expect(await env.groups.nextColor(), 0xFF7B4FD9);
    await env.groups.createGroup(name: 'A', color: 0xFF7B4FD9);
    expect(await env.groups.nextColor(), 0xFF0E8A8A);
    // Use all colours.
    final names = ['B', 'C', 'D', 'E', 'F', 'G'];
    final colors = kGroupColors.skip(1).map((e) => e.$2).toList();
    for (var i = 0; i < names.length; i++) {
      await env.groups.createGroup(name: names[i], color: colors[i]);
    }
    expect(await env.groups.nextColor(), 0xFF7B4FD9);
  });

  test('createTask with groupId and invalid groupId throws', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final t = await env.tasks.createTask(
      title: 'Read',
      day: '2025-12-22',
      groupId: g.id,
    );
    expect(t.groupId, g.id);

    await expectLater(
      () => env.tasks.createTask(
        title: 'Bad',
        day: '2025-12-22',
        groupId: 'nope',
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('setGroup moves, clears, no-ops, and validates groupId', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final t = await env.tasks.createTask(title: 'Read', day: '2025-12-22');

    final before = (await env.db.select(env.db.changeLogs).get()).length;
    await env.tasks.setGroup(t.id, g.id);
    final afterMove = await (env.db.select(
      env.db.changeLogs,
    )..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    expect(afterMove.length, before + 1);
    expect(afterMove.first.summary, 'Moved Read to Study');
    expect(afterMove.first.kind, 'task');

    // No-op when same.
    await env.tasks.setGroup(t.id, g.id);
    expect((await env.db.select(env.db.changeLogs).get()).length, before + 1);

    // Take out.
    await env.tasks.setGroup(t.id, null);
    final afterOut = await (env.db.select(
      env.db.changeLogs,
    )..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    expect(afterOut.first.summary, 'Took Read out of Study');

    // Invalid group.
    await expectLater(
      () => env.tasks.setGroup(t.id, 'missing'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('updateTask with only groupId changed gives move summary', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    await env.tasks.createTask(title: 'Read', day: '2025-12-22');
    final refreshed = (await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    )).single.task;

    await env.tasks.updateTask(
      refreshed.copyWith(groupId: Value<String?>(g.id)),
    );
    final logs = await (env.db.select(
      env.db.changeLogs,
    )..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    expect(logs.first.summary, 'Moved Read to Study');

    // Bad groupId on update.
    final refreshed2 = (await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    )).single.task;
    await expectLater(
      () => env.tasks.updateTask(
        refreshed2.copyWith(groupId: const Value<String?>('missing')),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('deleteGroup nulls tasks in one row and undo/redo restores', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final t1 = await env.tasks.createTask(
      title: 'Read',
      day: '2025-12-22',
      groupId: g.id,
    );
    final t2 = await env.tasks.createTask(
      title: 'Write',
      day: '2025-12-22',
      groupId: g.id,
    );

    final logCountBefore =
        (await env.db.select(env.db.changeLogs).get()).length;
    await env.groups.deleteGroup(g.id);
    final logCountAfter = (await env.db.select(env.db.changeLogs).get()).length;
    expect(logCountAfter, logCountBefore + 1); // single row

    final logs = await (env.db.select(
      env.db.changeLogs,
    )..orderBy([(c) => OrderingTerm.desc(c.seq)])).get();
    final delLog = logs.first;
    expect(delLog.summary, 'Deleted Study group');
    expect(delLog.kind, 'task');

    // Tasks still exist but groupId is null.
    final tasksAfter = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    );
    final byId = {for (final o in tasksAfter) o.task.id: o.task};
    expect(byId[t1.id]!.groupId, isNull);
    expect(byId[t2.id]!.groupId, isNull);
    expect(await env.groups.findByName('Study'), isNull);

    // Undo delete brings back group and puts tasks back.
    final undo1 = await env.history.undo(delLog.id);
    expect(undo1, isA<UndoApplied>());
    expect((await env.groups.findByName('Study'))?.id, g.id);
    final afterUndo = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    );
    final byId2 = {for (final o in afterUndo) o.task.id: o.task};
    expect(byId2[t1.id]!.groupId, g.id);
    expect(byId2[t2.id]!.groupId, g.id);

    // Redo (undo the undo row) deletes again.
    final undoRow =
        await (env.db.select(env.db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingle();
    expect(undoRow.undoOf, delLog.id);
    final redo = await env.history.undo(undoRow.id);
    expect(redo, isA<UndoApplied>());
    expect(await env.groups.findByName('Study'), isNull);
    final afterRedo = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    );
    final byId3 = {for (final o in afterRedo) o.task.id: o.task};
    expect(byId3[t1.id]!.groupId, isNull);
    expect(byId3[t2.id]!.groupId, isNull);
  });

  test('undo/redo of create and rename group', () async {
    final g = await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final createLog =
        await (env.db.select(env.db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingle();
    expect(createLog.summary, 'Added Study group');

    // Undo create.
    expect(await env.history.undo(createLog.id), isA<UndoApplied>());
    expect(await env.groups.findByName('Study'), isNull);
    // Redo create.
    final undoCreate =
        await (env.db.select(env.db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingle();
    expect(await env.history.undo(undoCreate.id), isA<UndoApplied>());
    expect((await env.groups.findByName('Study'))?.id, g.id);

    // Rename.
    await env.groups.updateGroup(g.id, name: 'Learning', color: 0xFF0E8A8A);
    final renameLog =
        await (env.db.select(env.db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingle();
    expect(renameLog.summary, 'Changed the Learning group');

    // Undo rename.
    expect(await env.history.undo(renameLog.id), isA<UndoApplied>());
    final afterUndo = (await env.groups.findByName('Study'))!;
    expect(afterUndo.name, 'Study');
    expect(afterUndo.color, 0xFF7B4FD9);

    // Redo rename.
    final undoRename =
        await (env.db.select(env.db.changeLogs)
              ..orderBy([(c) => OrderingTerm.desc(c.seq)])
              ..limit(1))
            .getSingle();
    expect(await env.history.undo(undoRename.id), isA<UndoApplied>());
    final afterRedo = (await env.groups.findByName('Learning'))!;
    expect(afterRedo.name, 'Learning');
    expect(afterRedo.color, 0xFF0E8A8A);
  });

  test('stale task snapshot without groupId key can still be undone', () async {
    final t = await env.tasks.createTask(title: 'Read', day: '2025-12-22');
    await env.tasks.updateTask(
      t.copyWith(title: 'Read more', updatedAtUtc: t.updatedAtUtc),
    );

    final log =
        await (env.db.select(env.db.changeLogs)
              ..where((c) => c.summary.equals('Renamed a task to Read more'))
              ..limit(1))
            .getSingle();

    // Simulate a pre-groupId snapshot: strip groupId from the "after" task data.
    final after = Map<String, dynamic>.from(jsonDecode(log.afterState!) as Map);
    final taskSnap = Map<String, dynamic>.from(after['task:${t.id}'] as Map);
    final data = Map<String, dynamic>.from(taskSnap['data'] as Map)
      ..remove('groupId');
    taskSnap['data'] = data;
    after['task:${t.id}'] = taskSnap;

    await (env.db.update(env.db.changeLogs)..where((c) => c.id.equals(log.id)))
        .write(ChangeLogsCompanion(afterState: Value(jsonEncode(after))));

    // Current DB row has groupId: null (fresh). Undo should still work.
    final result = await env.history.undo(log.id);
    expect(result, isA<UndoApplied>());

    final occ = await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22');
    expect(occ.single.task.title, 'Read');
  });

  test('deleteEverything leaves no groups and export has taskGroups', () async {
    await env.groups.createGroup(name: 'Study', color: 0xFF7B4FD9);
    final export1 = await env.export.exportJson();
    final decoded =
        (jsonDecode(export1) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(decoded.containsKey('taskGroups'), isTrue);
    final groups = decoded['taskGroups'] as List;
    expect(groups, hasLength(1));
    expect((groups.single as Map)['name'], 'Study');

    await env.db.deleteEverything();
    final counts = await tableCounts(env.db);
    expect(counts['taskGroups'], 0);
    // Other data tables also cleared (settings reseeded by design, not checked here).
    expect(counts['tasks'], 0);
  });
}
