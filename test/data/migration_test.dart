// A phone already holds a version 1 database: opening it with the new app
// must keep every row and add the task groups.
import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('version 1 data survives the step to version 5', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');

    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await old.customStatement('ALTER TABLE tasks DROP COLUMN group_id');
    await old.customStatement('DROP TABLE task_groups');
    await old.customStatement(
      "INSERT INTO tasks (id, title, day, time_minutes, created_at_utc, "
      "updated_at_utc) VALUES ('t1', 'Wash scooter', '2026-12-23', 780, "
      "'2026-12-22T00:00:00Z', '2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      "INSERT INTO task_completions (task_id, day, done, at_utc) "
      "VALUES ('t1', '2026-12-23', 1, '2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      "INSERT INTO bills (id, title, amount_minor, due_day, task_id, "
      "created_at_utc) VALUES ('b1', 'Internet', 100, '2026-12-23', 't1', "
      "'2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      'ALTER TABLE habits DROP COLUMN reminder_every_minutes',
    );
    await old.customStatement(
      'ALTER TABLE habits DROP COLUMN reminder_until_minutes',
    );
    await old.customStatement('ALTER TABLE habits DROP COLUMN note');
    await old.customStatement('ALTER TABLE habits DROP COLUMN at_most');
    await old.customStatement('ALTER TABLE habits DROP COLUMN gap_nudge');
    await old.customStatement(
      "INSERT INTO habits (id, name, kind, reminder_minutes, created_at_utc, "
      "updated_at_utc) VALUES ('h1', 'Gym', 'check', 1080, "
      "'2026-12-22T00:00:00Z', '2026-12-22T00:00:00Z')",
    );
    await old.customStatement('DROP TABLE wish_entries');
    await old.customStatement('DROP TABLE wishes');
    await old.customStatement('PRAGMA user_version = 1');
    final int settingsBefore = (await old.select(old.settings).get()).length;
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final Task task = (await db.select(db.tasks).get()).single;
    expect(task.title, 'Wash scooter');
    expect(task.timeMinutes, 780);
    expect(task.groupId, isNull);
    expect((await db.select(db.taskCompletions).get()).single.done, isTrue);
    expect((await db.select(db.bills).get()).single.taskId, 't1');
    expect((await db.select(db.settings).get()).length, settingsBefore);
    expect(await db.select(db.taskGroups).get(), isEmpty);
    final row = await db.customSelect('PRAGMA user_version').getSingle();
    expect(row.data.values.single, 5);
    final Habit habit = (await db.select(db.habits).get()).single;
    expect(habit.reminderMinutes, 1080);
    expect(habit.reminderEveryMinutes, isNull);
    expect(habit.note, '');
    expect(habit.atMost, isFalse);
    expect(habit.gapNudge, isTrue);
    expect(await db.select(db.wishes).get(), isEmpty);
    expect(await db.select(db.wishEntries).get(), isEmpty);
  });

  test('version 2 data survives the step to version 5', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig2');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await old.customStatement(
      'ALTER TABLE habits DROP COLUMN reminder_every_minutes',
    );
    await old.customStatement(
      'ALTER TABLE habits DROP COLUMN reminder_until_minutes',
    );
    await old.customStatement('ALTER TABLE habits DROP COLUMN note');
    await old.customStatement('ALTER TABLE habits DROP COLUMN at_most');
    await old.customStatement('ALTER TABLE habits DROP COLUMN gap_nudge');
    await old.customStatement(
      "INSERT INTO habits (id, name, kind, reminder_minutes, created_at_utc, "
      "updated_at_utc) VALUES ('h1', 'Gym', 'check', 1080, "
      "'2026-12-22T00:00:00Z', '2026-12-22T00:00:00Z')",
    );
    await old.customStatement('DROP TABLE wish_entries');
    await old.customStatement('DROP TABLE wishes');
    await old.customStatement('PRAGMA user_version = 2');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final Habit habit = (await db.select(db.habits).get()).single;
    expect(habit.name, 'Gym');
    expect(habit.reminderMinutes, 1080);
    expect(habit.reminderEveryMinutes, isNull);
    expect(habit.reminderUntilMinutes, isNull);
    expect(habit.note, '');
    expect(habit.atMost, isFalse);
    expect(habit.gapNudge, isTrue);
  });

  test('version 3 data survives the step to version 5', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig3');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await old.customStatement('ALTER TABLE habits DROP COLUMN note');
    await old.customStatement('ALTER TABLE habits DROP COLUMN at_most');
    await old.customStatement('ALTER TABLE habits DROP COLUMN gap_nudge');
    await old.customStatement(
      "INSERT INTO habits (id, name, kind, goal, unit, weekdays, "
      "reminder_minutes, reminder_every_minutes, reminder_until_minutes, "
      "created_at_utc, updated_at_utc) VALUES ('h1', 'Water', 'count', 2, "
      "'cups', '0,1,2,3,4,5,6', 480, 60, 1320, '2026-12-22T00:00:00Z', "
      "'2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      "INSERT INTO habit_entries (habit_id, day, value, at_utc) "
      "VALUES ('h1', '2026-12-22', 3, '2026-12-22T08:30:00Z')",
    );
    await old.customStatement('DROP TABLE wish_entries');
    await old.customStatement('DROP TABLE wishes');
    await old.customStatement('PRAGMA user_version = 3');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final Habit habit = (await db.select(db.habits).get()).single;
    expect(habit.name, 'Water');
    expect(habit.goal, 2);
    expect(habit.reminderEveryMinutes, 60);
    expect(habit.note, '');
    expect(habit.atMost, isFalse);
    expect(habit.gapNudge, isTrue);
    final HabitEntry entry = (await db.select(db.habitEntries).get()).single;
    expect(entry.value, 3);
    final row = await db.customSelect('PRAGMA user_version').getSingle();
    expect(row.data.values.single, 5);
  });

  test('version 4 data survives the step to version 5', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig4');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await old.customStatement(
      "INSERT INTO habits (id, name, kind, goal, unit, weekdays, "
      "reminder_minutes, reminder_every_minutes, reminder_until_minutes, "
      "note, at_most, gap_nudge, created_at_utc, updated_at_utc) "
      "VALUES ('h1', 'Water', 'count', 2, 'cups', '0,1,2,3,4,5,6', 480, "
      "60, 1320, 'Sip', 0, 1, '2026-12-22T00:00:00Z', "
      "'2026-12-22T00:00:00Z')",
    );
    await old.customStatement('DROP TABLE wish_entries');
    await old.customStatement('DROP TABLE wishes');
    await old.customStatement('PRAGMA user_version = 4');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final Habit habit = (await db.select(db.habits).get()).single;
    expect(habit.name, 'Water');
    expect(habit.note, 'Sip');
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name LIKE 'wish_entries_%' ORDER BY name",
        )
        .get();
    expect(indexes.map((r) => r.read<String>('name')), [
      'wish_entries_month_idx',
      'wish_entries_wish_idx',
    ]);
    expect(await db.select(db.wishes).get(), isEmpty);
    expect(await db.select(db.wishEntries).get(), isEmpty);
    final row = await db.customSelect('PRAGMA user_version').getSingle();
    expect(row.data.values.single, 5);
  });
}
