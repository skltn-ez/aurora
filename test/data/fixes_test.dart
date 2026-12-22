import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9)); // a Monday
  });

  tearDown(() => env.close());

  group('clearing nullable fields', () {
    test('task timeZone can be cleared while keeping the time', () async {
      final task = await env.tasks.createTask(
        title: 'A',
        day: '2025-12-22',
        timeMinutes: 600,
      );
      expect(task.timeZone, isNotNull);
      await env.tasks.updateTask(
        task.copyWith(timeZone: const Value<String?>(null)),
      );
      final row = await env.db.select(env.db.tasks).getSingle();
      expect(row.timeMinutes, 600);
      expect(row.timeZone, isNull);
    });

    test('habit goal, unit and reminder can be cleared', () async {
      final habit = await env.habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        unit: 'glasses',
        reminderMinutes: 540,
        timeZone: 'UTC',
      );
      await env.habits.updateHabit(
        habit.copyWith(
          goal: const Value<int?>(null),
          unit: const Value<String?>(null),
          reminderMinutes: const Value<int?>(null),
          timeZone: const Value<String?>(null),
        ),
      );
      final row = await env.db.select(env.db.habits).getSingle();
      expect(row.goal, isNull);
      expect(row.unit, isNull);
      expect(row.reminderMinutes, isNull);
      expect(row.timeZone, isNull);
    });

    test('category monthly limit can be cleared', () async {
      final cat = (await env.money.categories()).firstWhere(
        (c) => c.id == 'groceries',
      );
      await env.money.updateCategory(
        cat.copyWith(monthlyLimitMinor: const Value<int?>(null)),
      );
      expect(
        (await env.money.categoryById('groceries'))!.monthlyLimitMinor,
        isNull,
      );
    });

    test('deleting an income category clears its transactions', () async {
      await env.money.addTransaction(
        day: '2025-12-22',
        kind: 'income',
        amountMinor: 250000,
        categoryId: 'salary',
      );
      await env.money.deleteCategory('salary');
      final tx = (await env.db.select(env.db.transactions).get()).single;
      // Income never moves into an expense category.
      expect(tx.categoryId, isNull);
    });

    test('undoing payBill clears settledAtUtc again', () async {
      final bill = await env.money.addBill(
        title: 'Net',
        amountMinor: 100,
        dueDay: '2025-12-22',
      );
      await env.money.payBill(bill.id);
      expect(
        (await env.db.select(env.db.bills).getSingle()).settledAtUtc,
        isNotNull,
      );
      await env.history.undoLatest();
      final row = await env.db.select(env.db.bills).getSingle();
      expect(row.settled, isFalse);
      expect(row.settledAtUtc, isNull);
    });

    test('event times can be cleared on sync update', () async {
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-23',
        startMinutes: 600,
        endMinutes: 660,
        timeZone: 'UTC',
        source: 'google',
        externalId: 'g-1',
      );
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-23',
        source: 'google',
        externalId: 'g-1',
      );
      final row = await env.db.select(env.db.calendarEvents).getSingle();
      expect(row.startMinutes, isNull);
      expect(row.endMinutes, isNull);
      expect(row.timeZone, isNull);
      expect(row.externalId, 'g-1');
    });

    test('undo of a decided suggestion restores day and payload', () async {
      final s = await env.suggestions.create(
        kind: 'task',
        title: 'Move gym?',
        day: '2025-12-23',
        payload: const {'taskId': 'x'},
      );
      await env.suggestions.decide(s.id, 'accepted');
      await env.history.undoLatest();
      final row = await env.db.select(env.db.suggestions).getSingle();
      expect(row.state, 'open');
      expect(row.decidedAtUtc, isNull);
      expect(row.day, '2025-12-23');
      expect(row.payload, isNotNull);
    });

    test('meal item servings undo restores the old value', () async {
      final meal = await env.food.createMeal(
        day: '2025-12-22',
        items: const [MealItemDraft(name: 'Soup', kcal: 200, servings: 1)],
      );
      final item = (await env.db.select(env.db.mealItems).get()).single;
      await env.food.setServings(item.id, 3);
      expect((await env.db.select(env.db.mealItems).getSingle()).servings, 3);
      await env.history.undoLatest();
      expect((await env.db.select(env.db.mealItems).getSingle()).servings, 1);
      expect(meal.id, isNotEmpty);
    });

    test('undo of a deleted meal item brings it back', () async {
      await env.food.createMeal(
        day: '2025-12-22',
        items: const [
          MealItemDraft(name: 'One', kcal: 100),
          MealItemDraft(name: 'Two', kcal: 200),
        ],
      );
      final item = (await env.db.select(env.db.mealItems).get()).firstWhere(
        (i) => i.name == 'Two',
      );
      await env.food.deleteItem(item.id);
      expect(await env.db.select(env.db.mealItems).get(), hasLength(1));
      await env.history.undoLatest();
      final items = await env.db.select(env.db.mealItems).get();
      expect(items, hasLength(2));
      expect(items.map((i) => i.name), containsAll(['One', 'Two']));
    });
  });

  group('seeding and zones', () {
    test(
      'timeZone setting seeds empty and tasks use the device zone',
      () async {
        final zoneEnv = Env(
          now: DateTime.utc(2025, 12, 22, 9),
          zone: 'Asia/Kathmandu',
        );
        addTearDown(zoneEnv.close);
        final setting = await (zoneEnv.db.select(
          zoneEnv.db.settings,
        )..where((s) => s.key.equals(SettingKeys.timeZone))).getSingle();
        expect(setting.value, '');

        final task = await zoneEnv.tasks.createTask(
          title: 'A',
          day: '2025-12-22',
          timeMinutes: 600,
        );
        expect(task.timeZone, 'Asia/Kathmandu');
      },
    );

    test('missing settings are still filled on ensureDefaults', () async {
      await env.db.delete(env.db.settings).go();
      await env.db.ensureDefaults();
      expect(await env.db.select(env.db.settings).get(), isNotEmpty);
    });
  });

  group('undo ordering and redo', () {
    test('undo then redo of deleting a category with spending', () async {
      await env.money.addTransaction(
        day: '2025-12-10',
        kind: 'expense',
        amountMinor: 4200,
        categoryId: 'travel',
      );
      await env.money.deleteCategory('travel');

      // Undo: the category comes back and the spending points at it again.
      final undo = await env.history.undoLatest();
      expect(undo, isA<UndoApplied>());
      expect(await env.money.categoryById('travel'), isNotNull);
      var tx = (await env.db.select(env.db.transactions).get()).single;
      expect(tx.categoryId, 'travel');

      // Redo by undoing the undo row itself.
      final redo = await env.history.undo((undo as UndoApplied).changeId);
      expect(redo, isA<UndoApplied>());
      expect(await env.money.categoryById('travel'), isNull);
      tx = (await env.db.select(env.db.transactions).get()).single;
      expect(tx.categoryId, 'fun');
    });

    test('undo, redo, undo walks the same change back and forth', () async {
      await env.tasks.createTask(title: 'A', day: '2025-12-22');

      final undo = await env.history.undoLatest();
      expect(undo, isA<UndoApplied>());
      expect(
        await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22'),
        isEmpty,
      );

      // The undo row is itself undoable: that redoes the creation.
      final redo = await env.history.undo((undo as UndoApplied).changeId);
      expect(redo, isA<UndoApplied>());
      expect(
        await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22'),
        hasLength(1),
      );

      // The original row is live again, so undoLatest undoes it once more.
      final logs = await env.db.select(env.db.changeLogs).get();
      final original = logs.firstWhere((l) => l.undoOf == null);
      expect(original.undone, isFalse);
      await env.history.undoLatest();
      expect(
        await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22'),
        isEmpty,
      );
    });

    test('history entries expose undoOf so undo rows can be hidden', () async {
      await env.tasks.createTask(title: 'A', day: '2025-12-22');
      final created = (await env.history.watchHistory().first).single;
      await env.history.undo(created.id);
      final history = await env.history.watchHistory().first;
      final undoRow = history.firstWhere((h) => h.summary.startsWith('Undid'));
      expect(undoRow.undoOf, created.id);
      expect(history.firstWhere((h) => h.id == created.id).undone, isTrue);
    });
  });

  group('atomic increments and streams', () {
    test('fast taps on a routine habit all toggle', () async {
      final h = await env.habits.createHabit(
        name: 'Routine',
        kind: 'steps',
        steps: const ['One', 'Two', 'Three'],
      );
      await Future.wait([
        for (var i = 0; i < 4; i++)
          env.habits.toggleStep(h.id, '2025-12-22', 0),
      ]);
      final entry = await env.habits.entryOn(h.id, '2025-12-22');
      // Four toggles of the same step land on an even count.
      expect(entry?.doneSteps ?? '', isNot(contains('0')));
    });

    test('watchToday follows the clock across midnight', () async {
      await env.tasks.createTask(title: 'Today', day: '2025-12-22');
      final it = StreamIterator(env.tasks.watchToday());
      expect(await it.moveNext(), isTrue);
      expect(it.current.map((o) => o.day), everyElement('2025-12-22'));

      env.clock.advance(const Duration(days: 1));
      await env.tasks.createTask(title: 'Tomorrow', day: '2025-12-23');
      expect(await it.moveNext(), isTrue);
      expect(it.current.map((o) => o.day), everyElement('2025-12-23'));
      await it.cancel();
    });

    test('watchTables forwards read errors to the stream', () async {
      final stream = watchTables<int>(env.db, [env.db.tasks], () async {
        throw StateError('read failed');
      });
      await expectLater(stream.first, throwsStateError);
    });
  });

  group('bills and repeating tasks', () {
    test('payBill completes today\'s occurrence of a repeating task', () async {
      final task = await env.tasks.createTask(
        title: 'Pay rent',
        day: '2025-12-01',
        repeat: 'day',
      );
      final bill = await env.money.addBill(
        title: 'Rent',
        amountMinor: 100000,
        dueDay: '2025-12-22',
        taskId: task.id,
      );
      await env.money.payBill(bill.id);

      // The task row itself is not marked done; today's occurrence is.
      final row = await env.db.select(env.db.tasks).getSingle();
      expect(row.done, isFalse);
      final completions = await env.db.select(env.db.taskCompletions).get();
      expect(completions.single.day, '2025-12-22');
      expect(completions.single.done, isTrue);

      await env.history.undoLatest();
      expect(await env.db.select(env.db.taskCompletions).get(), isEmpty);
      expect((await env.db.select(env.db.bills).getSingle()).settled, isFalse);
    });
  });
}
