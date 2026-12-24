/// Undo must give back exactly what was there.
///
/// Every test takes a full snapshot of the user tables, runs one action inside
/// [HistoryRepository.runUndoable], checks that the action changed something,
/// undoes it and compares the snapshot row by row, every column except
/// `updatedAtUtc` (which only records when the row was last written).
library;

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Every user table, keyed by name, rows sorted into a stable order.
typedef Snap = Map<String, List<Map<String, Object?>>>;

Map<String, Object?> _row(Map<String, dynamic> json) {
  final out = <String, Object?>{...json};
  // The only column undo is allowed to move: it says when a row was written.
  out.remove('updatedAtUtc');
  return out;
}

String _key(Map<String, Object?> row) {
  final parts = row.entries.map((e) => '${e.key}=${e.value}').toList()..sort();
  return parts.join('|');
}

List<Map<String, Object?>> _rows<T>(
  List<T> rows,
  Map<String, dynamic> Function(T) toJson,
) {
  final out = <Map<String, Object?>>[for (final r in rows) _row(toJson(r))];
  out.sort((a, b) => _key(a).compareTo(_key(b)));
  return out;
}

/// A full snapshot of every user table. The change log is left out: undo
/// writes its own rows there, and they are not the user's data.
Future<Snap> snapshot(AuroraDatabase db) async => {
  'tasks': _rows(await db.select(db.tasks).get(), (r) => r.toJson()),
  'taskCompletions': _rows(
    await db.select(db.taskCompletions).get(),
    (r) => r.toJson(),
  ),
  'groups': _rows(await db.select(db.taskGroups).get(), (r) => r.toJson()),
  'habits': _rows(await db.select(db.habits).get(), (r) => r.toJson()),
  'habitSteps': _rows(await db.select(db.habitSteps).get(), (r) => r.toJson()),
  'habitEntries': _rows(
    await db.select(db.habitEntries).get(),
    (r) => r.toJson(),
  ),
  'meals': _rows(await db.select(db.meals).get(), (r) => r.toJson()),
  'mealItems': _rows(await db.select(db.mealItems).get(), (r) => r.toJson()),
  'transactions': _rows(
    await db.select(db.transactions).get(),
    (r) => r.toJson(),
  ),
  'categories': _rows(await db.select(db.categories).get(), (r) => r.toJson()),
  'bills': _rows(await db.select(db.bills).get(), (r) => r.toJson()),
  'memory': _rows(await db.select(db.memoryFacts).get(), (r) => r.toJson()),
  'memoryProposals': _rows(
    await db.select(db.memoryProposals).get(),
    (r) => r.toJson(),
  ),
  'wishes': _rows(await db.select(db.wishes).get(), (r) => r.toJson()),
  'wishEntries': _rows(
    await db.select(db.wishEntries).get(),
    (r) => r.toJson(),
  ),
};

void main() {
  late Env env;

  setUp(() {
    // A Monday, 9:00 am local.
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });
  tearDown(() => env.close());

  const day = '2025-12-22';

  /// Snapshot, run [act] as one undoable action, prove it changed something,
  /// undo it and prove every table is back row for row.
  Future<void> expectUndoRestores(
    String name,
    Future<void> Function() act,
  ) async {
    final before = await snapshot(env.db);
    final action = await env.history.runUndoable(act);
    expect(action.isEmpty, isFalse, reason: '$name logged no change');
    expect(
      await snapshot(env.db),
      isNot(before),
      reason: '$name changed nothing',
    );

    final undo = await env.history.undoAction(action);
    expect(undo, isA<UndoApplied>(), reason: '$name: $undo');
    expect(await snapshot(env.db), before, reason: name);
  }

  group('tasks', () {
    test('create', () async {
      await expectUndoRestores('task create', () async {
        await env.tasks.createTask(title: 'Gym', day: day);
      });
    });

    test('edit of every field', () async {
      final group = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      final task = await env.tasks.createTask(title: 'Gym', day: day);
      await expectUndoRestores('task edit', () async {
        await env.tasks.updateTask(
          task.copyWith(
            title: 'Gym, longer',
            day: '2025-12-23',
            timeMinutes: Value(780),
            timeZone: const Value<String?>('Asia/Kathmandu'),
            reminderLeadMinutes: 30,
            repeat: 'weekday',
            groupId: Value(group.id),
            done: true,
            source: 'aurora',
          ),
        );
      });
    });

    test('done', () async {
      final task = await env.tasks.createTask(title: 'Gym', day: day);
      await expectUndoRestores('task done', () async {
        await env.tasks.setDone(task.id, day, true);
      });
    });

    test('done on one day of a repeating task', () async {
      final task = await env.tasks.createTask(
        title: 'Walk',
        day: day,
        repeat: 'day',
      );
      await expectUndoRestores('repeating task done', () async {
        await env.tasks.setDone(task.id, '2025-12-23', true);
      });
    });

    test('delete with completions', () async {
      final task = await env.tasks.createTask(
        title: 'Walk',
        day: day,
        repeat: 'day',
      );
      await env.tasks.setDone(task.id, day, true);
      await env.tasks.setDone(task.id, '2025-12-23', true);
      expect(await env.db.select(env.db.taskCompletions).get(), hasLength(2));
      await expectUndoRestores('task delete with completions', () async {
        await env.tasks.deleteTask(task.id);
      });
    });

    test('move to another day', () async {
      final task = await env.tasks.createTask(title: 'Gym', day: day);
      await expectUndoRestores('task move', () async {
        await env.tasks.updateTask(task.copyWith(day: '2025-12-26'));
      });
    });

    test('move to another day with a time uses clockText', () async {
      final task = await env.tasks.createTask(title: 'Gym', day: day);
      await env.tasks.updateTask(
        task.copyWith(day: '2025-12-26', timeMinutes: Value(780)),
      );
      final summary = (await env.history.watchHistory().first).first.summary;
      expect(summary, contains(clockText(780)));
      expect(summary, contains('1:00 pm'));
    });

    test('group change', () async {
      final group = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      final task = await env.tasks.createTask(title: 'Gym', day: day);
      await expectUndoRestores('task group change', () async {
        await env.tasks.setGroup(task.id, group.id);
      });
    });
  });

  group('groups', () {
    test('create', () async {
      await expectUndoRestores('group create', () async {
        await env.groups.createGroup(name: 'Study', color: kGroupColors[1].$2);
      });
    });

    test('rename', () async {
      final group = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      await expectUndoRestores('group rename', () async {
        await env.groups.updateGroup(group.id, name: 'Work');
      });
    });

    test('colour', () async {
      final group = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      await expectUndoRestores('group colour', () async {
        await env.groups.updateGroup(group.id, color: kGroupColors[2].$2);
      });
    });

    test('delete with tasks inside', () async {
      final group = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      await env.tasks.createTask(title: 'Read', day: day, groupId: group.id);
      await env.tasks.createTask(title: 'Write', day: day, groupId: group.id);
      await expectUndoRestores('group delete with tasks', () async {
        await env.groups.deleteGroup(group.id);
      });
      // The tasks are back in their group, not merely back.
      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks.map((t) => t.groupId), everyElement(group.id));
    });
  });

  group('habits', () {
    test('create with steps', () async {
      await expectUndoRestores('habit create', () async {
        await env.habits.createHabit(
          name: 'Routine',
          kind: 'steps',
          steps: const ['Wash', 'Brush', 'Dress'],
        );
      });
    });

    test('edit including repeat reminders', () async {
      final habit = await env.habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        unit: 'glasses',
        reminderMinutes: 540,
        timeZone: 'UTC',
      );
      await expectUndoRestores('habit edit', () async {
        await env.habits.updateHabit(
          habit.copyWith(
            name: 'Water, more',
            goal: const Value<int?>(10),
            unit: Value('cups'),
            weekdays: '0,2,4',
            reminderMinutes: const Value<int?>(600),
            reminderEveryMinutes: const Value<int?>(60),
            reminderUntilMinutes: const Value<int?>(1200),
            timeZone: Value('Asia/Kathmandu'),
          ),
        );
      });
    });

    test('steps changed and reordered', () async {
      final habit = await env.habits.createHabit(
        name: 'Routine',
        kind: 'steps',
        steps: const ['One', 'Two', 'Three'],
      );
      await expectUndoRestores('habit steps reorder', () async {
        await env.habits.updateHabit(
          habit,
          steps: const ['Three', 'One', 'Four'],
        );
      });
      final steps = await env.db.select(env.db.habitSteps).get();
      expect(steps.map((s) => s.body), ['One', 'Two', 'Three']);
    });

    test('entry set', () async {
      final habit = await env.habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        unit: 'glasses',
      );
      await expectUndoRestores('habit entry', () async {
        await env.habits.setEntry(habitId: habit.id, day: day, value: 5);
      });
    });

    test('entry with doneSteps', () async {
      final habit = await env.habits.createHabit(
        name: 'Routine',
        kind: 'steps',
        steps: const ['One', 'Two', 'Three'],
      );
      await expectUndoRestores('habit doneSteps', () async {
        await env.habits.setEntry(
          habitId: habit.id,
          day: day,
          doneSteps: {0, 2},
        );
      });
    });

    test('delete with steps and entries', () async {
      final habit = await env.habits.createHabit(
        name: 'Routine',
        kind: 'steps',
        steps: const ['One', 'Two'],
      );
      await env.habits.setEntry(habitId: habit.id, day: day, doneSteps: {1});
      await expectUndoRestores('habit delete', () async {
        await env.habits.deleteHabit(habit.id);
      });
      expect(await env.db.select(env.db.habitSteps).get(), hasLength(2));
      expect(await env.db.select(env.db.habitEntries).get(), hasLength(1));
    });
  });

  group('food', () {
    test('meal create', () async {
      await expectUndoRestores('meal create', () async {
        await env.food.createMeal(
          day: day,
          mealType: 'Lunch',
          items: const [
            MealItemDraft(name: 'Rice', kcal: 200, servings: 1.5),
            MealItemDraft(name: 'Dal', kcal: 150, proteinG: 9),
          ],
        );
      });
    });

    test('meal edit', () async {
      final meal = await env.food.createMeal(
        day: day,
        mealType: 'Lunch',
        items: const [MealItemDraft(name: 'Rice', kcal: 200)],
      );
      await expectUndoRestores('meal edit', () async {
        await env.food.updateMeal(
          meal.copyWith(mealType: 'Dinner', note: 'Late', day: '2025-12-21'),
        );
      });
    });

    test('item removed', () async {
      await env.food.createMeal(
        day: day,
        mealType: 'Lunch',
        items: const [
          MealItemDraft(name: 'Rice', kcal: 200),
          MealItemDraft(name: 'Dal', kcal: 150),
        ],
      );
      final item = (await env.db.select(env.db.mealItems).get()).firstWhere(
        (i) => i.name == 'Dal',
      );
      await expectUndoRestores('meal item removed', () async {
        await env.food.deleteItem(item.id);
      });
    });

    test('meal delete', () async {
      final meal = await env.food.createMeal(
        day: day,
        mealType: 'Lunch',
        items: const [
          MealItemDraft(name: 'Rice', kcal: 200),
          MealItemDraft(name: 'Dal', kcal: 150),
        ],
      );
      await expectUndoRestores('meal delete', () async {
        await env.food.deleteMeal(meal.id);
      });
      expect(await env.db.select(env.db.mealItems).get(), hasLength(2));
    });
  });

  group('money', () {
    test('add', () async {
      await expectUndoRestores('money add', () async {
        await env.money.addTransaction(
          day: day,
          kind: 'expense',
          amountMinor: 4200,
          categoryId: 'travel',
          note: 'Taxi',
        );
      });
    });

    test('edit', () async {
      final tx = await env.money.addTransaction(
        day: day,
        kind: 'expense',
        amountMinor: 4200,
        categoryId: 'travel',
        note: 'Taxi',
      );
      await expectUndoRestores('money edit', () async {
        await env.money.updateTransaction(
          tx.copyWith(
            amountMinor: 5300,
            categoryId: const Value<String?>('out'),
            note: 'Taxi + tip',
            day: '2025-12-21',
          ),
        );
      });
    });

    test('delete', () async {
      final tx = await env.money.addTransaction(
        day: day,
        kind: 'income',
        amountMinor: 250000,
        categoryId: 'salary',
        note: 'Pay',
      );
      await expectUndoRestores('money delete', () async {
        await env.money.deleteTransaction(tx.id);
      });
    });
  });

  group('categories', () {
    test('create', () async {
      await expectUndoRestores('category create', () async {
        await env.money.createCategory(name: 'Pets', kind: 'expense');
      });
    });

    test('limit', () async {
      final cat = (await env.money.categoryById('groceries'))!;
      await expectUndoRestores('category limit', () async {
        await env.money.updateCategory(
          cat.copyWith(monthlyLimitMinor: const Value<int?>(1500000)),
        );
      });
    });

    test('delete with transactions inside', () async {
      await env.money.addTransaction(
        day: day,
        kind: 'expense',
        amountMinor: 4200,
        categoryId: 'travel',
      );
      await expectUndoRestores('category delete', () async {
        await env.money.deleteCategory('travel');
      });
      final tx = (await env.db.select(env.db.transactions).get()).single;
      expect(tx.categoryId, 'travel');
    });
  });

  group('bills', () {
    test('add', () async {
      await expectUndoRestores('bill add', () async {
        await env.money.addBill(
          title: 'Net',
          amountMinor: 100000,
          dueDay: '2025-12-25',
        );
      });
    });

    test('paid', () async {
      final bill = await env.money.addBill(
        title: 'Net',
        amountMinor: 100000,
        dueDay: '2025-12-25',
      );
      final task = await env.tasks.createTask(
        title: 'Pay net',
        day: '2025-12-25',
      );
      await env.money.deleteBill(bill.id);
      final linked = await env.money.addBill(
        title: 'Net',
        amountMinor: 100000,
        dueDay: '2025-12-25',
        taskId: task.id,
      );
      await expectUndoRestores('bill paid', () async {
        await env.money.payBill(linked.id);
      });
      // The task it marked done is open again.
      expect((await env.db.select(env.db.tasks).getSingle()).done, isFalse);
      expect(await env.db.select(env.db.transactions).get(), isEmpty);
    });

    test('delete', () async {
      final bill = await env.money.addBill(
        title: 'Net',
        amountMinor: 100000,
        dueDay: '2025-12-25',
      );
      await expectUndoRestores('bill delete', () async {
        await env.money.deleteBill(bill.id);
      });
    });
  });

  group('memory', () {
    Future<MemoryFact> saved(
      String text, {
      String topic = MemoryTopics.routine,
    }) async {
      final result = await env.memory.add(text: text, topic: topic);
      return (result as MemorySaved).fact;
    }

    test('add', () async {
      await expectUndoRestores('memory add', () async {
        await env.memory.add(
          text: 'I like tea in the morning',
          topic: MemoryTopics.food,
        );
      });
    });

    test('edit', () async {
      final fact = await saved('I like tea');
      await expectUndoRestores('memory edit', () async {
        await env.memory.edit(
          fact.id,
          text: 'I like coffee',
          topic: MemoryTopics.food,
        );
      });
    });

    test('delete', () async {
      final fact = await saved('I like tea');
      await expectUndoRestores('memory delete', () async {
        await env.memory.delete(fact.id);
      });
    });

    test('forget everything', () async {
      await saved('I like tea');
      await env.memory.propose(
        text: 'I go to the gym on Mondays',
        topic: MemoryTopics.routine,
      );
      final before = await snapshot(env.db);
      final handle = await env.memory.clearAll();
      final cleared = await snapshot(env.db);
      expect(cleared, isNot(before));
      expect(cleared['memory'], isEmpty);
      expect(cleared['memoryProposals'], isEmpty);

      await handle.restore();
      expect(await snapshot(env.db), before);
    });
  });

  group('undo rules', () {
    test('an older action leaves a newer one on another item alone', () async {
      final older = await env.history.runUndoable(() async {
        await env.tasks.createTask(title: 'Older', day: day);
      });
      await env.tasks.createTask(title: 'Newer', day: day);

      expect(await env.history.undoAction(older), isA<UndoApplied>());
      final titles = [
        for (final t in await env.db.select(env.db.tasks).get()) t.title,
      ];
      expect(titles, ['Newer']);
    });

    test('an older action on the same item is refused', () async {
      final task = await env.tasks.createTask(title: 'One', day: day);
      final older = await env.history.runUndoable(() async {
        await env.tasks.updateTask(task.copyWith(title: 'One, edited'));
      });
      final edited = await env.db.select(env.db.tasks).getSingle();
      await env.tasks.updateTask(edited.copyWith(title: 'One, later'));

      final before = await snapshot(env.db);
      expect(await env.history.undoAction(older), isA<UndoConflict>());
      expect(await snapshot(env.db), before);
      expect(
        (await env.db.select(env.db.tasks).getSingle()).title,
        'One, later',
      );
    });

    test('undo twice does nothing the second time', () async {
      final action = await env.history.runUndoable(() async {
        await env.tasks.createTask(title: 'Gym', day: day);
      });
      expect(await env.history.undoAction(action), isA<UndoApplied>());
      final afterFirst = await snapshot(env.db);

      expect(await env.history.undoAction(action), isA<UndoAlreadyDone>());
      expect(await snapshot(env.db), afterFirst);
    });

    test('an action that throws in the middle leaves nothing behind', () async {
      final before = await snapshot(env.db);
      await expectLater(
        env.history.runUndoable(() async {
          await env.tasks.createTask(title: 'One', day: day);
          await env.money.addTransaction(
            day: day,
            kind: 'expense',
            amountMinor: 100,
          );
          throw StateError('stopped');
        }),
        throwsStateError,
      );
      expect(await snapshot(env.db), before);
    });
  });
}
