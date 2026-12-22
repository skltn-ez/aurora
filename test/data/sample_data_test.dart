import 'package:aurora/agent/checkins/checkin_facts.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 6, 15, 9)); // Monday
  });

  tearDown(() => env.close());

  Future<Map<String, int>> counts() => tableCounts(env.db);

  test('every id is marked and no change-log rows are written', () async {
    final sample = SampleData(env.db, env.ctx);
    final before = await counts();
    await sample.add();

    final groups = await env.db.select(env.db.taskGroups).get();
    final tasks = await env.db.select(env.db.tasks).get();
    final habits = await env.db.select(env.db.habits).get();
    final meals = await env.db.select(env.db.meals).get();
    final txs = await env.db.select(env.db.transactions).get();
    final bills = await env.db.select(env.db.bills).get();

    expect(groups.where((g) => isSampleId(g.id)).length, 2);
    expect(
      tasks.where((t) => isSampleId(t.id)).length,
      greaterThanOrEqualTo(14),
    );
    expect(habits.where((h) => isSampleId(h.id)).length, 5);
    expect(meals.where((m) => isSampleId(m.id)), isNotEmpty);
    expect(txs.where((t) => isSampleId(t.id)), isNotEmpty);
    expect(bills.where((b) => isSampleId(b.id)).length, 3);

    // All sample rows are marked.
    expect(
      tasks.where((t) => t.source == 'sample').every((t) => isSampleId(t.id)),
      isTrue,
    );
    expect(
      habits.where((h) => h.source == 'sample').every((h) => isSampleId(h.id)),
      isTrue,
    );
    expect(
      meals.where((m) => m.source == 'sample').every((m) => isSampleId(m.id)),
      isTrue,
    );
    expect(
      txs.where((t) => t.source == 'sample').every((t) => isSampleId(t.id)),
      isTrue,
    );
    // All created rows have sample ids.
    for (final t in tasks) {
      if (isSampleId(t.id)) expect(t.source, 'sample');
    }
    for (final h in habits) {
      if (isSampleId(h.id)) expect(h.source, 'sample');
    }

    // No change-log rows were written by add().
    expect(
      (await env.db.select(env.db.changeLogs).get()).length,
      before['changeLogs'],
    );
    expect(
      (await env.db.select(env.db.changeTargets).get()).length,
      before['changeTargets'],
    );
  });

  test('check-ins never see sample rows, only the user own ones', () async {
    await env.tasks.createTask(title: 'Mine', day: env.ctx.today());
    await SampleData(env.db, env.ctx).add();
    final facts = await CheckInFacts.load(env.db, env.ctx, env.ctx.clock());
    expect(facts.tasks.single.title, 'Mine');
    expect(facts.completions, isEmpty);
    expect(facts.habits, isEmpty);
    expect(facts.habitEntries, isEmpty);
    expect(facts.bills, isEmpty);
    expect(facts.monthExpenses, isEmpty);
    expect(facts.meals, isEmpty);
    expect(facts.mealItems, isEmpty);
    expect(facts.tomorrowTimedCount, 0);
  });

  test('45 expenses, and habits as old as their first entry', () async {
    await SampleData(env.db, env.ctx).add();
    final spent = await (env.db.select(
      env.db.transactions,
    )..where((t) => t.kind.equals('expense'))).get();
    expect(spent, hasLength(45));
    expect(spent.where((t) => t.categoryId == null), isEmpty);
    final first = (await env.db.select(env.db.habitEntries).get())
        .map((e) => e.day)
        .reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    for (final h in await env.db.select(env.db.habits).get()) {
      expect(h.createdAtUtc.compareTo(first), lessThan(0));
    }
  });

  test('adding twice is the same as once', () async {
    final sample = SampleData(env.db, env.ctx);
    await sample.add();
    final once = await counts();
    await sample.add();
    expect(await counts(), once);
    expect(await sample.isPresent(), isTrue);
  });

  test('add then remove leaves every table exactly as it was', () async {
    final sample = SampleData(env.db, env.ctx);
    // User's own rows of every kind.
    final group = await env.groups.createGroup(
      name: 'Work',
      color: kGroupColors.first.$2,
    );
    final task = await env.tasks.createTask(
      title: 'My task',
      day: env.ctx.today(),
      groupId: group.id,
    );
    final habit = await env.habits.createHabit(name: 'My habit', kind: 'check');
    await env.habits.setEntry(
      habitId: habit.id,
      day: env.ctx.today(),
      value: 1,
    );
    final meal = await env.food.createMeal(
      day: env.ctx.today(),
      mealType: 'Lunch',
      items: const [MealItemDraft(name: 'Rice', kcal: 200)],
    );
    await env.money.addTransaction(
      day: env.ctx.today(),
      kind: 'expense',
      amountMinor: 5000,
      note: 'Coffee',
    );
    await env.money.addBill(
      title: 'Rent',
      amountMinor: 100000,
      dueDay: addDays(env.ctx.today(), 5),
    );

    final before = await counts();
    // Sanity: we actually created rows.
    expect(before['tasks'], greaterThan(0));
    expect(before['habits'], greaterThan(0));
    expect(before['meals'], greaterThan(0));
    expect(before['transactions'], greaterThan(0));
    expect(before['bills'], greaterThan(0));

    await sample.add();
    expect(await sample.isPresent(), isTrue);
    await sample.remove();
    expect(await sample.isPresent(), isFalse);
    expect(await counts(), before);

    // The user's rows are still there.
    final tasks = await env.db.select(env.db.tasks).get();
    expect(tasks.any((t) => t.id == task.id && t.title == 'My task'), isTrue);
    final meals = await env.db.select(env.db.meals).get();
    expect(meals.any((m) => m.id == meal.id), isTrue);
  });

  test('paid sample bill transaction is removed, user data kept', () async {
    final sample = SampleData(env.db, env.ctx);
    // A user transaction that must survive.
    await env.money.addTransaction(
      day: env.ctx.today(),
      kind: 'expense',
      amountMinor: 9900,
      note: 'My coffee',
    );
    await sample.add();

    // Pay a sample bill through the real repo (creates a normal-id tx).
    final sampleBills = (await env.db.select(env.db.bills).get())
        .where((b) => isSampleId(b.id))
        .toList();
    expect(sampleBills, isNotEmpty);
    await env.money.payBill(sampleBills.first.id);

    // The paid-bill tx exists and is NOT a sample id.
    final txsAfterPay = await env.db.select(env.db.transactions).get();
    final paidTx = txsAfterPay.where(
      (t) => t.source == 'bill' && !isSampleId(t.id),
    );
    expect(paidTx, isNotEmpty);

    final beforeRemoveUserTx = txsAfterPay
        .where((t) => t.note == 'My coffee')
        .length;
    await sample.remove();

    final txs = await env.db.select(env.db.transactions).get();
    // Paid sample-bill tx is gone.
    expect(txs.where((t) => t.source == 'bill' && !isSampleId(t.id)), isEmpty);
    // User tx remains.
    expect(txs.where((t) => t.note == 'My coffee').length, beforeRemoveUserTx);
    // No sample rows remain.
    expect(txs.any((t) => isSampleId(t.id)), isFalse);
    expect(
      (await env.db.select(env.db.bills).get()).any((b) => isSampleId(b.id)),
      isFalse,
    );

    // Change-log rows that named the sample bill are gone (no undo of sample).
    final targets = await env.db.select(env.db.changeTargets).get();
    expect(targets.any((t) => t.target.contains('sample-')), isFalse);
  });

  test(
    "user's task in a sample group keeps the task, clears groupId",
    () async {
      final sample = SampleData(env.db, env.ctx);
      await sample.add();
      final home = (await env.db.select(env.db.taskGroups).get()).firstWhere(
        (g) => g.id == 'sample-group-home',
      );

      // User creates their own task in the sample group.
      final myTask = await env.tasks.createTask(
        title: 'My own task',
        day: env.ctx.today(),
        groupId: home.id,
      );

      await sample.remove();

      final tasks = await env.db.select(env.db.tasks).get();
      final mine = tasks.firstWhere((t) => t.id == myTask.id);
      expect(mine.title, 'My own task');
      expect(mine.groupId, isNull); // group gone, task stays
      // No sample groups remain.
      expect(
        (await env.db.select(env.db.taskGroups).get()).any(
          (g) => isSampleId(g.id),
        ),
        isFalse,
      );
    },
  );

  test('existing "study" group is reused and not deleted', () async {
    final sample = SampleData(env.db, env.ctx);
    final myStudy = await env.groups.createGroup(
      name: 'Study',
      color: kGroupColors[2].$2,
    );
    await sample.add();

    final groups = await env.db.select(env.db.taskGroups).get();
    // No duplicate Study group was created.
    final studyGroups = groups
        .where((g) => g.name.trim().toLowerCase() == 'study')
        .toList();
    expect(studyGroups.length, 1);
    expect(studyGroups.single.id, myStudy.id);

    // Sample tasks can reference the user's group.
    final tasks = await env.db.select(env.db.tasks).get();
    final sampleStudyTasks = tasks.where(
      (t) => isSampleId(t.id) && t.groupId == myStudy.id,
    );
    expect(sampleStudyTasks, isNotEmpty);

    await sample.remove();

    // User's group still exists.
    final groupsAfter = await env.db.select(env.db.taskGroups).get();
    expect(groupsAfter.any((g) => g.id == myStudy.id), isTrue);
    // Sample tasks are gone.
    expect(
      (await env.db.select(env.db.tasks).get()).any((t) => isSampleId(t.id)),
      isFalse,
    );
  });

  test('deleted category becomes null on sample transactions', () async {
    final sample = SampleData(env.db, env.ctx);
    // Delete a built-in expense category.
    await env.money.deleteCategory('groceries');
    expect(await env.money.categoryById('groceries'), isNull);

    await sample.add();

    final txs = (await env.db.select(env.db.transactions).get())
        .where((t) => isSampleId(t.id) && t.kind == 'expense')
        .toList();
    expect(txs, isNotEmpty);
    // No transaction points at the deleted category.
    expect(txs.any((t) => t.categoryId == 'groceries'), isFalse);
    // At least some have a category and some may be null depending on rotation;
    // groceries was rotated in, so some should have landed as null.
    expect(txs.any((t) => t.categoryId == null), isTrue);
  });
}
