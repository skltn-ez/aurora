/// Made-up data the user can add and remove to explore the screens.
///
/// Every row it makes has an id that starts with [sampleIdPrefix]. That is the
/// only mark: no settings, no change-log rows, and no other table is touched.
library;

import 'package:drift/drift.dart';

import 'aurora_database.dart';
import 'time.dart';
import 'watch.dart';

part 'sample_rows.dart';

const String sampleIdPrefix = 'sample-';

/// True when [id] belongs to a row made by [SampleData].
bool isSampleId(String id) => id.startsWith(sampleIdPrefix);

class SampleData {
  SampleData(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  /// Whether any sample row is present right now.
  Stream<bool> watchPresent() => watchTables(db, [
    db.taskGroups,
    db.tasks,
    db.habits,
    db.meals,
    db.transactions,
    db.bills,
  ], isPresent);

  /// Whether any sample row is present right now.
  Future<bool> isPresent() async {
    if (await _anyGroup()) return true;
    if (await _any(db.tasks, db.tasks.id)) return true;
    if (await _any(db.habits, db.habits.id)) return true;
    if (await _any(db.meals, db.meals.id)) return true;
    if (await _any(db.transactions, db.transactions.id)) return true;
    if (await _any(db.bills, db.bills.id)) return true;
    return false;
  }

  Future<bool> _any<Tbl extends Table, Row>(
    TableInfo<Tbl, Row> table,
    GeneratedColumn<String> idCol,
  ) async {
    final row =
        await (db.select(table)
              ..where((_) => idCol.like('$sampleIdPrefix%'))
              ..limit(1))
            .get();
    return row.isNotEmpty;
  }

  Future<bool> _anyGroup() async {
    final row =
        await (db.select(db.taskGroups)
              ..where((g) => g.id.like('$sampleIdPrefix%'))
              ..limit(1))
            .get();
    return row.isNotEmpty;
  }

  /// Inserts the made-up rows. Does nothing when sample data is already there.
  Future<void> add() async {
    if (await isPresent()) return;
    final today = ctx.today();
    final now = ctx.clock().toUtc().toIso8601String();

    await db.transaction(() async {
      // Groups: reuse an existing group with the same name (any case).
      final existing = await db.select(db.taskGroups).get();
      String? studyId;
      String? homeId;
      for (final g in existing) {
        final name = g.name.trim().toLowerCase();
        if (name == 'study') studyId = g.id;
        if (name == 'home') homeId = g.id;
      }
      if (studyId == null) {
        studyId = 'sample-group-study';
        await db
            .into(db.taskGroups)
            .insert(
              TaskGroupsCompanion.insert(
                id: studyId,
                name: 'Study',
                color: 0xFF7B4FD9,
                position: const Value(0),
                createdAtUtc: now,
              ),
            );
      }
      if (homeId == null) {
        homeId = 'sample-group-home';
        await db
            .into(db.taskGroups)
            .insert(
              TaskGroupsCompanion.insert(
                id: homeId,
                name: 'Home',
                color: 0xFF0E8A8A,
                position: const Value(1),
                createdAtUtc: now,
              ),
            );
      }

      Future<void> task({
        required String id,
        required String title,
        required String day,
        int? timeMinutes,
        String repeat = '',
        bool done = false,
        String? groupId,
      }) {
        return db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: id,
                title: title,
                day: day,
                timeMinutes: Value(timeMinutes),
                timeZone: Value(timeMinutes == null ? null : ctx.zoneName),
                reminderLeadMinutes: const Value(0),
                repeat: Value(repeat),
                groupId: Value(groupId),
                done: Value(done),
                source: const Value('sample'),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
      }

      // ~14 tasks (including 3 bill tasks below).
      await task(
        id: 'sample-task-today-time',
        title: 'Buy groceries',
        day: today,
        timeMinutes: 9 * 60,
      );
      await task(
        id: 'sample-task-today-notime',
        title: 'Tidy the desk',
        day: today,
        groupId: homeId,
      );
      await task(
        id: 'sample-task-late',
        title: 'Return library book',
        day: addDays(today, -1),
        timeMinutes: 18 * 60,
      );
      await task(
        id: 'sample-task-done-today',
        title: 'Morning walk',
        day: today,
        timeMinutes: 8 * 60,
        done: true,
      );
      await task(
        id: 'sample-task-future-study',
        title: 'Read chapter 4',
        day: addDays(today, 3),
        timeMinutes: 16 * 60,
        groupId: studyId,
      );
      await task(
        id: 'sample-task-future-meals',
        title: 'Plan weekend meals',
        day: addDays(today, 5),
      );
      await task(
        id: 'sample-task-done-past',
        title: 'Water the plants',
        day: addDays(today, -3),
        done: true,
      );
      await task(
        id: 'sample-task-pickup',
        title: 'Pick up package',
        day: addDays(today, 1),
        timeMinutes: 11 * 60 + 30,
      );
      await task(
        id: 'sample-task-curtains',
        title: 'Wash the curtains',
        day: addDays(today, 10),
        groupId: homeId,
      );

      // Repeating daily (anchor 5 days ago).
      final dailyAnchor = addDays(today, -5);
      await task(
        id: 'sample-task-repeat-daily',
        title: 'Take vitamins',
        day: dailyAnchor,
        timeMinutes: 7 * 60 + 30,
        repeat: 'day',
      );
      for (final offset in [-5, -3, -1, 0]) {
        final d = addDays(today, offset);
        await db
            .into(db.taskCompletions)
            .insert(
              TaskCompletionsCompanion.insert(
                taskId: 'sample-task-repeat-daily',
                day: d,
                done: const Value(true),
                atUtc: Value('${d}T07:45:00.000Z'),
              ),
            );
      }

      // Repeating weekly (anchor 14 days ago, same weekday as today).
      final weeklyAnchor = addDays(today, -14);
      await task(
        id: 'sample-task-repeat-weekly',
        title: 'Clean the room',
        day: weeklyAnchor,
        timeMinutes: 17 * 60,
        repeat: 'week',
        groupId: homeId,
      );
      for (final weeksBack in [2, 1]) {
        final d = addDays(today, -7 * weeksBack);
        await db
            .into(db.taskCompletions)
            .insert(
              TaskCompletionsCompanion.insert(
                taskId: 'sample-task-repeat-weekly',
                day: d,
                done: const Value(true),
                atUtc: Value('${d}T17:10:00.000Z'),
              ),
            );
      }

      // Bills (unpaid) + their tasks, like the money screen does.
      await _addBill(
        now: now,
        id: 'sample-bill-electricity',
        title: 'Electricity',
        amountMinor: 180000,
        dueDay: addDays(today, 2),
        taskId: 'sample-task-bill-electricity',
        taskTitle: 'Pay electricity bill',
        groupId: homeId,
      );
      await _addBill(
        now: now,
        id: 'sample-bill-internet',
        title: 'Internet',
        amountMinor: 120000,
        dueDay: addDays(today, 9),
        taskId: 'sample-task-bill-internet',
        taskTitle: 'Pay internet bill',
        groupId: null,
      );
      await _addBill(
        now: now,
        id: 'sample-bill-water',
        title: 'Water',
        amountMinor: 45000,
        dueDay: addDays(today, 20),
        taskId: 'sample-task-bill-water',
        taskTitle: 'Pay water bill',
        groupId: null,
      );

      await _addHabits(now: now, today: today);
      await _addMeals(now: now, today: today);
      await _addMoney(now: now, today: today);
    });
  }

  /// Removes all sample rows. User rows stay exactly as they were.
  Future<void> remove() async {
    await db.transaction(() async {
      // User's own tasks in a sample group stay, with groupId cleared.
      final sampleGroups = await (db.select(
        db.taskGroups,
      )..where((g) => g.id.like('$sampleIdPrefix%'))).get();
      final sampleGroupIds = sampleGroups.map((g) => g.id).toSet();
      if (sampleGroupIds.isNotEmpty) {
        final grouped = await (db.select(
          db.tasks,
        )..where((t) => t.groupId.isIn(sampleGroupIds.toList()))).get();
        for (final t in grouped) {
          if (!isSampleId(t.id)) {
            await (db.update(db.tasks)..where((x) => x.id.equals(t.id))).write(
              const TasksCompanion(groupId: Value<String?>(null)),
            );
          }
        }
      }

      // Paid sample bill -> transaction with a normal id (find via change log).
      final allTargets = await db.select(db.changeTargets).get();
      final byChange = <String, List<String>>{};
      for (final t in allTargets) {
        byChange.putIfAbsent(t.changeId, () => []).add(t.target);
      }
      final logs = await db.select(db.changeLogs).get();
      final undone = {for (final l in logs) l.id: l.undone};
      final extraTxIds = <String>{};
      final sampleChangeIds = <String>{};
      for (final e in byChange.entries) {
        final targets = e.value;
        final hasSample = targets.any((t) {
          final sep = t.indexOf(':');
          return sep >= 0 && isSampleId(t.substring(sep + 1));
        });
        if (!hasSample) continue;
        sampleChangeIds.add(e.key);
        final hasSampleBill = targets.any(
          (t) => t.startsWith('bill:$sampleIdPrefix'),
        );
        if (hasSampleBill && undone[e.key] == false) {
          for (final t in targets) {
            if (t.startsWith('transaction:')) {
              final id = t.substring('transaction:'.length);
              if (!isSampleId(id)) extraTxIds.add(id);
            }
          }
        }
      }

      // Delete change-log rows/targets that name a sample row (cascade removes targets).
      if (sampleChangeIds.isNotEmpty) {
        await (db.delete(
          db.changeTargets,
        )..where((t) => t.changeId.isIn(sampleChangeIds.toList()))).go();
        await (db.delete(
          db.changeLogs,
        )..where((c) => c.id.isIn(sampleChangeIds.toList()))).go();
      }

      // Delete the paid-sample-bill transactions (normal ids).
      for (final id in extraTxIds) {
        await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
      }

      // Delete sample rows (children first; cascade would also cover most).
      await (db.delete(
        db.taskCompletions,
      )..where((c) => c.taskId.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.habitEntries,
      )..where((e) => e.habitId.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.habitSteps,
      )..where((s) => s.habitId.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.mealItems,
      )..where((i) => i.mealId.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.mealItems,
      )..where((i) => i.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.bills,
      )..where((b) => b.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.transactions,
      )..where((t) => t.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.meals,
      )..where((m) => m.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.tasks,
      )..where((t) => t.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.habits,
      )..where((h) => h.id.like('$sampleIdPrefix%'))).go();
      await (db.delete(
        db.taskGroups,
      )..where((g) => g.id.like('$sampleIdPrefix%'))).go();
    });
  }
}
