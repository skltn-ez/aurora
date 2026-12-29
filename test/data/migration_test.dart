// A phone already holds a version 1 database: opening it with the new app
// must keep every row and add the task groups.
import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Strip the schema 6 online parts from a database to make it look like an
/// older one. The triggers must go before any column they mention.
Future<void> stripSync(AuroraDatabase db) async {
  final triggers = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'trigger' "
        "AND name LIKE 'sync_%'",
      )
      .get();
  for (final row in triggers) {
    await db.customStatement('DROP TRIGGER "${row.read<String>('name')}"');
  }
  await db.customStatement('DROP TABLE IF EXISTS sync_marks');
  await db.customStatement('DROP TABLE IF EXISTS sync_state');
}

void main() {
  test('version 1 data survives the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');

    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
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
    expect(row.data.values.single, 9);
    final Habit habit = (await db.select(db.habits).get()).single;
    expect(habit.reminderMinutes, 1080);
    expect(habit.reminderEveryMinutes, isNull);
    expect(habit.note, '');
    expect(habit.atMost, isFalse);
    expect(habit.gapNudge, isTrue);
    expect(await db.select(db.wishes).get(), isEmpty);
    expect(await db.select(db.wishEntries).get(), isEmpty);
  });

  test('version 2 data survives the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig2');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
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

  test('version 3 data survives the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig3');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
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
    expect(row.data.values.single, 9);
  });

  test('version 4 data survives the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig4');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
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
    expect(row.data.values.single, 9);
  });

  test('version 5 data survives the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig5');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
    await old.customStatement(
      "INSERT INTO tasks (id, title, day, time_minutes, reminder_lead_minutes, "
      "repeat, done, source, created_at_utc, updated_at_utc) VALUES ('t1', "
      "'Wash scooter', '2026-12-23', 780, 10, '', 0, 'user', "
      "'2026-12-22T00:00:00Z', '2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      "INSERT INTO wishes (id, name, price_minor, plan, note, created_at_utc) "
      "VALUES ('w1', 'Bike', 100, 'time', '', '2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      "INSERT INTO wish_entries (id, wish_id, amount_minor, month, day, "
      "made_at_utc) VALUES ('e1', 'w1', 50, '2026-12', '2026-12-22', "
      "'2026-12-22T00:00:00Z')",
    );
    await old.customStatement('PRAGMA user_version = 5');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final Task task = (await db.select(db.tasks).get()).single;
    expect(task.title, 'Wash scooter');
    final Wish wish = (await db.select(db.wishes).get()).single;
    expect(wish.name, 'Bike');
    final WishEntry entry = (await db.select(db.wishEntries).get()).single;
    expect(entry.amountMinor, 50);
    expect(await db.select(db.syncMarks).get(), isEmpty);
    final state = await db.select(db.syncState).getSingle();
    expect(state.following, isFalse);
    expect(state.applying, isFalse);
    expect(state.lastStamp, 0);
    final row = await db.customSelect('PRAGMA user_version').getSingle();
    expect(row.data.values.single, 9);
    // The triggers exist and mark new changes once following is on.
    await db.customStatement(
      'UPDATE sync_state SET following = 1 WHERE id = 1',
    );
    await db.customStatement(
      "INSERT INTO tasks (id, title, day, time_minutes, reminder_lead_minutes, "
      "repeat, done, source, created_at_utc, updated_at_utc) VALUES ('t2', "
      "'New', '2026-12-24', 780, 0, '', 0, 'user', "
      "'2026-12-24T00:00:00Z', '2026-12-24T00:00:00Z')",
    );
    expect(await db.select(db.syncMarks).get(), hasLength(1));
  });

  for (final int from in <int>[6, 7]) {
    test(
      'version $from keeps its rows and marks and reads online again',
      () async {
        final Directory dir = Directory.systemTemp.createTempSync(
          'aurora_mig6',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final File file = File('${dir.path}/aurora.sqlite');
        final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
        await old.customStatement('UPDATE sync_state SET following = 1');
        await old.customStatement(
          "INSERT INTO tasks (id, title, day, time_minutes, reminder_lead_minutes, "
          "repeat, done, source, created_at_utc, updated_at_utc) VALUES ('t1', "
          "'Wash scooter', '2026-12-23', 780, 10, '', 0, 'user', "
          "'2026-12-22T00:00:00Z', '2026-12-22T00:00:00Z')",
        );
        await old.customStatement(
          "INSERT INTO settings (key, type, value) "
          "VALUES ('online.cursor', 'text', '12:492')",
        );
        await old.customStatement(
          "DELETE FROM sync_marks WHERE tbl = 'settings'",
        );
        if (from == 6) {
          await old.customStatement('ALTER TABLE sync_marks DROP COLUMN seen');
        }
        await old.customStatement('PRAGMA user_version = $from');
        await old.close();

        final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
        addTearDown(db.close);
        expect((await db.select(db.tasks).get()).single.title, 'Wash scooter');
        final SyncMark mark = (await db.select(db.syncMarks).get()).single;
        expect(mark.tbl, 'tasks');
        expect(mark.dirty, isTrue);
        expect(mark.stamp, greaterThan(0));
        expect(mark.seen, 0);
        final Setting cursor = await (db.select(
          db.settings,
        )..where((s) => s.key.equals('online.cursor'))).getSingle();
        expect(cursor.value, '12:0');
        final state = await db.select(db.syncState).getSingle();
        expect(state.following, isTrue);
        expect(state.applying, isFalse);
      },
    );
  }

  test('version 8 events survive the step to version 9', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_mig9');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await stripSync(old);
    for (final String column in <String>[
      'location',
      'own_location',
      'own_location_all',
    ]) {
      await old.customStatement(
        'ALTER TABLE calendar_events DROP COLUMN $column',
      );
    }
    await old.customStatement(
      "INSERT INTO calendar_events (id, title, day, start_minutes, source, "
      "reminder_lead_minutes, created_at_utc, updated_at_utc) VALUES ('e1', "
      "'Workshop', '2026-12-31', 420, '3', 30, '2026-12-22T00:00:00Z', "
      "'2026-12-22T00:00:00Z')",
    );
    await old.customStatement(
      'CREATE TABLE sync_marks (tbl TEXT NOT NULL, pk TEXT NOT NULL, '
      'stamp INTEGER NOT NULL, dirty INTEGER NOT NULL DEFAULT 1, sent TEXT, '
      'seen INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (tbl, pk))',
    );
    await old.customStatement(
      'CREATE TABLE sync_state (id INTEGER NOT NULL PRIMARY KEY, '
      'following INTEGER NOT NULL DEFAULT 0, applying INTEGER NOT NULL '
      'DEFAULT 0, last_stamp INTEGER NOT NULL DEFAULT 0)',
    );
    await old.customStatement('PRAGMA user_version = 8');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final CalendarEvent event =
        (await db.select(db.calendarEvents).get()).single;
    expect(event.title, 'Workshop');
    expect(event.reminderLeadMinutes, 30);
    expect(event.location, isNull);
    expect(event.ownLocation, isNull);
    expect(event.ownLocationAll, isNull);
  });

  test('what does not belong to Aurora is removed on opening', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_own');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    Future<Set<String>> names(AuroraDatabase db) async => <String>{
      for (final row
          in await db
              .customSelect('SELECT type, name FROM sqlite_master')
              .get())
        '${row.read<String>('type')} ${row.read<String>('name')}',
    };
    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    final Set<String> own = await names(old);
    await old.customStatement('CREATE TABLE android_metadata (locale TEXT)');
    await old.customStatement('CREATE TABLE "od""d" (a TEXT)');
    await old.customStatement('CREATE INDEX odd_idx ON "od""d" (a)');
    await old.customStatement('CREATE VIEW peek AS SELECT * FROM settings');
    await old.customStatement(
      'CREATE TRIGGER sync_extra AFTER INSERT ON tasks BEGIN '
      'DELETE FROM habits; END',
    );
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await names(db), <String>{...own, 'table android_metadata'});
  });
}
