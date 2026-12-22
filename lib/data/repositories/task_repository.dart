/// Tasks with repeat rules and per-occurrence completion.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../models.dart';
import '../settings_keys.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

class TaskRepository {
  TaskRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  Future<String> _zoneFor(String? zone) async => zone ?? await _defaultZone();

  Future<String> _defaultZone() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(SettingKeys.timeZone))).getSingleOrNull();
    // '' means "the device's zone".
    final value = row?.value ?? '';
    return value.isEmpty ? ctx.zoneName : value;
  }

  /// Create a task. [day] is `yyyy-MM-dd`; [timeMinutes] is wall-clock minute
  /// of day in [timeZone] (null = no time). [repeat] is '', 'day', 'weekday'
  /// or 'week'.
  Future<Task> createTask({
    required String title,
    required String day,
    int? timeMinutes,
    String? timeZone,
    int reminderLeadMinutes = 0,
    String repeat = '',
    String source = 'user',
    String who = 'user',
  }) => db.transaction(() async {
    final id = newId();
    final now = ctx.clock().toUtc().toIso8601String();
    final zone = await _zoneFor(timeZone);
    await db
        .into(db.tasks)
        .insert(
          Task(
            id: id,
            title: title,
            day: day,
            timeMinutes: timeMinutes,
            timeZone: timeMinutes == null ? null : zone,
            reminderLeadMinutes: reminderLeadMinutes,
            repeat: repeat,
            done: false,
            source: source,
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
    final after = {'task:$id': await _snap.task(id)};
    await _recorder.record(
      who: who,
      kind: 'task',
      summary: 'Added $title',
      before: const {},
      after: after,
    );
    return (await _byId(id))!;
  });

  Future<Task?> _byId(String id) =>
      (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Replace a task's fields. Pass the full row (from a previous read).
  Future<void> updateTask(Task task, {String who = 'user'}) =>
      db.transaction(() async {
        final before = {'task:${task.id}': await _snap.task(task.id)};
        final existing = await _byId(task.id);
        if (existing == null) throw StateError('task ${task.id} is gone');
        final summary = _describeUpdate(existing, task);
        await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
          task
              .copyWith(updatedAtUtc: ctx.clock().toUtc().toIso8601String())
              .toCompanion(false),
        );
        final after = {'task:${task.id}': await _snap.task(task.id)};
        await _recorder.record(
          who: who,
          kind: 'task',
          summary: summary,
          before: before,
          after: after,
        );
      });

  /// The readable Analytics sentence for a task edit, mirroring the design.
  String _describeUpdate(Task o, Task n) {
    if (o.done != n.done) {
      return '${n.done ? 'Finished' : 'Reopened'} ${n.title}';
    }
    if (o.title != n.title) return 'Renamed a task to ${n.title}';
    if (o.day != n.day || o.timeMinutes != n.timeMinutes) {
      final at = n.timeMinutes == null
          ? n.day
          : '${n.day}, ${clockText(n.timeMinutes!)}';
      // day is stored yyyy-MM-dd; the design shows friendly names, the repo
      // keeps the exact day so nothing is lost.
      return 'Moved ${n.title} to $at';
    }
    if (o.reminderLeadMinutes != n.reminderLeadMinutes) {
      return 'Reminder for ${n.title} set to '
          '${n.reminderLeadMinutes == 0 ? 'on time' : '${n.reminderLeadMinutes} min before'}';
    }
    if (o.repeat != n.repeat) {
      return 'Changed how often ${n.title} repeats';
    }
    return 'Edited ${n.title}';
  }

  /// Mark an occurrence done or not done. For one-off tasks this sets
  /// [Tasks.done]; for repeating tasks it writes the per-occurrence row.
  Future<void> setDone(
    String taskId,
    String day,
    bool done, {
    String who = 'user',
  }) => db.transaction(() async {
    final task = await _byId(taskId);
    if (task == null) throw StateError('task $taskId is gone');
    final before = {'task:$taskId': await _snap.task(taskId)};
    final repeats = repeatFromString(task.repeat) != RepeatRule.never;
    if (repeats) {
      final existing =
          await (db.select(db.taskCompletions)
                ..where((c) => c.taskId.equals(taskId) & c.day.equals(day)))
              .getSingleOrNull();
      if (done) {
        await db
            .into(db.taskCompletions)
            .insertOnConflictUpdate(
              TaskCompletion(
                taskId: taskId,
                day: day,
                done: true,
                atUtc: ctx.clock().toUtc().toIso8601String(),
              ).toCompanion(false),
            );
      } else if (existing != null) {
        await (db.delete(
          db.taskCompletions,
        )..where((c) => c.taskId.equals(taskId) & c.day.equals(day))).go();
      }
    } else {
      await (db.update(db.tasks)..where((t) => t.id.equals(taskId))).write(
        task
            .copyWith(
              done: done,
              updatedAtUtc: ctx.clock().toUtc().toIso8601String(),
            )
            .toCompanion(false),
      );
    }
    final fresh = await _byId(taskId);
    final after = {'task:$taskId': await _snap.task(taskId)};
    await _recorder.record(
      who: who,
      kind: 'task',
      summary:
          '${done ? 'Finished' : 'Reopened'} ${fresh?.title ?? task.title}',
      before: before,
      after: after,
    );
  });

  /// Delete a task and its completions. Bills linked to it are part of the
  /// snapshot: the delete clears their taskId, and Undo puts the link back.
  Future<void> deleteTask(String taskId, {String who = 'user'}) =>
      db.transaction(() async {
        final task = await _byId(taskId);
        if (task == null) return;
        final before = <String, Object?>{
          'task:$taskId': await _snap.task(taskId),
        };
        final linkedBills = await (db.select(
          db.bills,
        )..where((b) => b.taskId.equals(taskId))).get();
        for (final bill in linkedBills) {
          before['bill:${bill.id}'] = await _snap.bill(bill.id);
        }
        await (db.delete(db.tasks)..where((t) => t.id.equals(taskId))).go();
        await _recorder.record(
          who: who,
          kind: 'task',
          summary: 'Deleted ${task.title}',
          before: before,
          after: <String, Object?>{
            'task:$taskId': null,
            for (final bill in linkedBills)
              'bill:${bill.id}': await _snap.bill(bill.id),
          },
        );
      });

  /// All occurrences overlapping [fromDay]..[toDay], with completion state.
  Future<List<TaskOccurrence>> occurrencesBetween(
    String fromDay,
    String toDay,
  ) async {
    final tasks = await db.select(db.tasks).get();
    final out = <TaskOccurrence>[];
    final completions = <String, Map<String, bool>>{};
    for (final task in tasks) {
      final rule = repeatFromString(task.repeat);
      if (rule == RepeatRule.never) {
        if (task.day.compareTo(fromDay) >= 0 &&
            task.day.compareTo(toDay) <= 0) {
          out.add(
            TaskOccurrence(
              task: task,
              day: task.day,
              done: task.done,
              repeats: false,
            ),
          );
        }
        continue;
      }
      final days = occurrenceDays(rule, task.day, fromDay, toDay);
      if (days.isEmpty) continue;
      final rows = await (db.select(
        db.taskCompletions,
      )..where((c) => c.taskId.equals(task.id))).get();
      final byDay = {for (final c in rows) c.day: c.done};
      completions[task.id] = byDay;
      for (final d in days) {
        out.add(
          TaskOccurrence(
            task: task,
            day: d,
            done: byDay[d] ?? false,
            repeats: true,
          ),
        );
      }
    }
    out.sort((a, b) {
      final c = a.day.compareTo(b.day);
      if (c != 0) return c;
      final at = a.timeMinutes ?? 99999;
      final bt = b.timeMinutes ?? 99999;
      if (at != bt) return at.compareTo(bt);
      return a.task.title.compareTo(b.task.title);
    });
    return out;
  }

  /// Occurrences on one day (today's list, for example).
  Stream<List<TaskOccurrence>> watchDay(String day) => watchTables(db, [
    db.tasks,
    db.taskCompletions,
  ], () => occurrencesBetween(day, day));

  /// Today's occurrences. The day is resolved on every read so the stream
  /// follows the clock across midnight.
  Stream<List<TaskOccurrence>> watchToday() =>
      watchTables(db, [db.tasks, db.taskCompletions], () {
        final today = ctx.today();
        return occurrencesBetween(today, today);
      });

  /// Open one-off tasks whose day has passed, plus today's unfinished ones
  /// when [includeToday] is set. Repeating tasks are not "overdue": their
  /// next occurrence simply comes around.
  Stream<List<TaskOccurrence>> watchOpen() =>
      watchTables(db, [db.tasks, db.taskCompletions], () async {
        final today = ctx.today();
        final all = await db.select(db.tasks).get();
        final out = <TaskOccurrence>[];
        for (final task in all) {
          if (repeatFromString(task.repeat) != RepeatRule.never) continue;
          if (task.day.compareTo(today) > 0 || task.done) continue;
          out.add(
            TaskOccurrence(
              task: task,
              day: task.day,
              done: task.done,
              repeats: false,
            ),
          );
        }
        out.sort((a, b) => a.day.compareTo(b.day));
        return out;
      });

  /// Occurrences from today through [days] days ahead (the Coming up list).
  Stream<List<TaskOccurrence>> watchComingUp({int days = 14}) =>
      watchTables(db, [db.tasks, db.taskCompletions], () {
        final today = ctx.today();
        return occurrencesBetween(today, addDays(today, days));
      });

  /// The next timed, not-done occurrence, or null.
  Stream<TaskOccurrence?> watchNext() =>
      watchTables(db, [db.tasks, db.taskCompletions], () async {
        final today = ctx.today();
        final all = await occurrencesBetween(today, addDays(today, 60));
        for (final o in all) {
          if (o.task.timeMinutes != null && !o.done) return o;
        }
        return null;
      });
}
