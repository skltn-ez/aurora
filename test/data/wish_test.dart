import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });

  tearDown(() => env.close());

  Future<String> addPhone({
    int savedAlreadyMinor = 0,
    String targetMonth = '2026-06',
  }) async {
    final wish = await env.wishes.addWish(
      name: 'New phone',
      priceMinor: 4000000,
      plan: 'time',
      targetMonth: targetMonth,
      savedAlreadyMinor: savedAlreadyMinor,
    );
    return wish.id;
  }

  /// Budget 35,000, spent 23,920, 4,000 set aside: 7,080 left. The phone has
  /// 16,000 saved, 12,000 of it from November.
  Future<String> workedExample() async {
    env.clock.now = DateTime.utc(2025, 11, 10, 9);
    final id = await addPhone(targetMonth: '2026-06');
    await env.wishes.setAside(id, 1200000);
    env.clock.now = DateTime.utc(2025, 12, 22, 9);
    await env.wishes.setAside(id, 400000);
    await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 2392000,
      categoryId: 'groceries',
    );
    return id;
  }

  Future<int> left() async =>
      (await env.money.monthBudget('2025-12')).leftMinor;

  test('worked example: set aside 2,000 more, then undo', () async {
    final id = await workedExample();
    var budget = await env.money.monthBudget('2025-12');
    expect(budget.budgetMinor, 3500000);
    expect(budget.spentMinor, 2392000);
    expect(budget.asideMinor, 400000);
    expect(budget.leftMinor, 708000);
    // Category totals and limits are unchanged by savings.
    final groceries = budget.categories.firstWhere(
      (c) => c.category.id == 'groceries',
    );
    expect(groceries.spentMinor, 2392000);
    expect(groceries.limitMinor, 1200000);

    final action = await env.history.runUndoable(
      () => env.wishes.setAside(id, 200000),
    );
    expect(await left(), 508000);

    expect(await env.history.undoAction(action), isA<UndoApplied>());
    expect(await left(), 708000);
  });

  test('worked example: delete New phone returns all budget savings', () async {
    final id = await workedExample();
    final action = await env.history.runUndoable(
      () => env.wishes.deleteWish(id),
    );
    expect(await left(), 2308000);
    // The correction is minus the 12,000 saved before this month.
    final corrections = (await env.wishes.allEntries())
        .where((e) => e.wishId == null)
        .toList();
    expect(corrections.single.amountMinor, -1200000);
    expect(corrections.single.month, '2025-12');

    expect(await env.history.undoAction(action), isA<UndoApplied>());
    expect(await left(), 708000);
    expect((await env.wishes.entriesForWish(id)).length, 2);
  });

  test(
    'worked example: buy for 15,000 returns 1,000 and adds no expense',
    () async {
      final id = await workedExample();
      final beforeTxs = (await env.money.watchTransactions().first).length;
      final action = await env.history.runUndoable(
        () => env.wishes.buyWish(id, 1500000),
      );
      expect(await left(), 808000);
      expect((await env.money.watchTransactions().first).length, beforeTxs);
      final wish = await env.wishes.wishById(id);
      expect(wish!.doneDay, '2025-12-22');
      expect(wish.paidMinor, 1500000);
      expect(wish.expenseTransactionId, isNull);
      final leftover = (await env.wishes.entriesForWish(id)).last;
      expect(leftover.amountMinor, -100000);
      expect(leftover.month, '2025-12');

      expect(await env.history.undoAction(action), isA<UndoApplied>());
      expect(await left(), 708000);
      expect((await env.wishes.wishById(id))!.doneDay, isNull);
    },
  );

  test(
    'worked example: buy for 40,000 expenses 24,000 and goes over',
    () async {
      final id = await workedExample();
      final action = await env.history.runUndoable(
        () => env.wishes.buyWish(id, 4000000),
      );
      final budget = await env.money.monthBudget('2025-12');
      expect(budget.spentMinor, 4792000);
      expect(budget.leftMinor, -1692000);
      final txs = await env.money.watchTransactions().first;
      final extra = txs.firstWhere((t) => t.source == 'wish');
      expect(extra.kind, 'expense');
      expect(extra.amountMinor, 2400000);
      expect(extra.categoryId, 'fun');
      expect(extra.day, '2025-12-22');
      expect((await env.wishes.wishById(id))!.expenseTransactionId, extra.id);

      expect(await env.history.undoAction(action), isA<UndoApplied>());
      expect(await left(), 708000);
      expect(
        (await env.money.watchTransactions().first).where(
          (t) => t.source == 'wish',
        ),
        isEmpty,
      );
    },
  );

  test('buy falls back to Other when Fun is gone', () async {
    final id = await addPhone();
    await env.money.deleteCategory('fun');
    final other = await env.money.createCategory(
      name: 'Other',
      kind: 'expense',
    );
    await env.wishes.buyWish(id, 200000);
    final tx = (await env.money.watchTransactions().first).singleWhere(
      (t) => t.source == 'wish',
    );
    expect(tx.categoryId, other.id);
    expect(tx.amountMinor, 200000);
  });

  test('remove a bought wish keeps this month and undo restores it', () async {
    final id = await workedExample();
    await env.wishes.buyWish(id, 1500000);
    final before = await left();
    final action = await env.history.runUndoable(
      () => env.wishes.removeBoughtWish(id),
    );
    expect(await left(), before, reason: 'nothing changes in the budget');
    final correction = (await env.wishes.allEntries())
        .where((e) => e.wishId == null)
        .single;
    // 4,000 saved this month less 1,000 returned on buying.
    expect(correction.amountMinor, 300000);

    expect(await env.history.undoAction(action), isA<UndoApplied>());
    expect((await env.wishes.wishById(id))!.doneDay, '2025-12-22');
  });

  test(
    'Saved already never touches the budget when a wish is deleted',
    () async {
      env.clock.now = DateTime.utc(2025, 11, 10, 9);
      final id = await addPhone(savedAlreadyMinor: 500000);
      await env.wishes.setAside(id, 1200000);
      env.clock.now = DateTime.utc(2025, 12, 22, 9);
      await env.wishes.setAside(id, 400000);
      expect(await left(), 3100000);
      await env.wishes.deleteWish(id);
      // 12,000 from budgets comes back; the 5,000 Saved already does not.
      expect(await left(), 4700000);
    },
  );

  test('take back money saved in an earlier month', () async {
    env.clock.now = DateTime.utc(2025, 11, 10, 9);
    final id = await addPhone();
    await env.wishes.setAside(id, 1000000);
    env.clock.now = DateTime.utc(2025, 12, 22, 9);
    await env.wishes.takeBack(id, 400000);
    final plan = await env.wishes.planForWish(id);
    expect(plan.savedMinor, 600000);
    expect(plan.thisMonthMinor, -400000);
    expect(plan.startOfMonthLeftMinor, 3000000);
    expect(await left(), 3900000);
    // Never more than is saved.
    await env.wishes.takeBack(id, 9900000);
    expect((await env.wishes.planForWish(id)).savedMinor, 0);
  });

  test(
    'a new month starts with aside zero and counts down the target',
    () async {
      env.clock.now = DateTime.utc(2026, 1, 10, 9);
      final id = await addPhone(targetMonth: '2026-02');
      await env.wishes.setAside(id, 500000);
      final jan = await env.money.monthBudget('2026-01');
      expect(jan.asideMinor, 500000);
      expect(jan.leftMinor, 3000000);
      expect((await env.wishes.planForWish(id)).months, 2);

      env.clock.now = DateTime.utc(2026, 2, 10, 9);
      final feb = await env.money.monthBudget('2026-02');
      expect(feb.asideMinor, 0);
      expect(feb.leftMinor, 3500000);
      final plan = await env.wishes.planForWish(id);
      expect(plan.months, 1);
      expect(plan.startOfMonthLeftMinor, 3500000);
      expect(plan.monthlyNeedMinor, 3500000);
    },
  );

  test('switching the plan carries the worked out value over', () async {
    env.clock.now = DateTime.utc(2025, 12, 22, 9);
    final wish = await env.wishes.addWish(
      name: 'Chair',
      priceMinor: 1200000,
      plan: 'time',
      targetMonth: '2026-03',
    );
    // December through March is four months.
    expect((await env.wishes.planForWish(wish.id)).monthlyNeedMinor, 300000);

    await env.wishes.editWish(wish.id, plan: 'amount');
    var changed = (await env.wishes.wishById(wish.id))!;
    expect(changed.plan, 'amount');
    expect(changed.monthlyMinor, 300000);
    expect(changed.targetMonth, isNull);

    await env.wishes.editWish(wish.id, plan: 'time');
    changed = (await env.wishes.wishById(wish.id))!;
    expect(changed.plan, 'time');
    expect(changed.monthlyMinor, isNull);
    expect(changed.targetMonth, '2026-03');
  });

  test('roomFor uses usual spending and the other unbought wishes', () async {
    env.clock.now = DateTime.utc(2025, 12, 22, 9);
    for (final (month, amount) in [
      ('2025-09', 2000000),
      ('2025-10', 3000000),
      ('2025-11', 4000000),
    ]) {
      await env.money.addTransaction(
        day: '$month-02',
        kind: 'expense',
        amountMinor: amount,
        categoryId: 'groceries',
      );
    }
    await env.money.addTransaction(
      day: '2025-11-15',
      kind: 'income',
      amountMinor: 9000000,
      categoryId: 'salary',
    );
    await env.money.addTransaction(
      day: '2025-12-15',
      kind: 'expense',
      amountMinor: 2000000,
      categoryId: 'groceries',
    );
    expect(await env.wishes.usualSpending(), 3000000);

    final a = await env.wishes.addWish(
      name: 'A',
      priceMinor: 1000000,
      plan: 'time',
      targetMonth: '2026-01',
    );
    await env.wishes.addWish(
      name: 'B',
      priceMinor: 400000,
      plan: 'time',
      targetMonth: '2026-01',
    );
    final bought = await env.wishes.addWish(
      name: 'Bought',
      priceMinor: 800000,
      plan: 'time',
      targetMonth: '2026-01',
    );
    await env.wishes.buyWish(bought.id, 800000);

    // 35,000 budget less 30,000 usual less B's 2,000 (A is excluded).
    expect(await env.wishes.roomFor(wishId: a.id), 300000);
    // Monthly room for the new wish excludes both unbought needs.
    expect(await env.wishes.roomFor(), -200000);
    expect(await env.wishes.smallestMonthsToFit(a.id), 4);
  });

  test('a first month recorded only from its middle is not usual', () async {
    await env.money.addTransaction(
      day: '2025-11-22',
      kind: 'expense',
      amountMinor: 50000,
    );
    expect(await env.wishes.usualSpending(), isNull);
    await env.money.addTransaction(
      day: '2025-10-02',
      kind: 'expense',
      amountMinor: 150000,
    );
    expect(await env.wishes.usualSpending(), 100000);
  });

  test('taken back "Saved already" money stays after a delete', () async {
    final id = await addPhone(savedAlreadyMinor: 500000);
    expect(await left(), 3500000);
    await env.wishes.takeBack(id, 200000);
    expect(await left(), 3700000);
    await env.wishes.deleteWish(id);
    expect(await left(), 3700000);
  });

  test('usual is null until one full month has data', () async {
    env.clock.now = DateTime.utc(2025, 12, 22, 9);
    await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 100000,
      categoryId: 'groceries',
    );
    expect(await env.wishes.usualSpending(), isNull);
    expect(await env.wishes.roomFor(), 3500000);
  });

  test('change log and analytics name wish changes as money', () async {
    final id = await addPhone();
    await env.wishes.setAside(id, 400000);
    final history = await env.db.select(env.db.changeLogs).get();
    expect(history.map((h) => h.kind).toSet(), {'money'});
    expect(history.map((h) => h.summary), contains('Wish added'));
    expect(history.map((h) => h.summary), contains('Set aside for New phone'));
    final analytics = await env.history.watchAnalytics().first;
    expect(analytics.byKind['money'], greaterThanOrEqualTo(2));
  });

  test(
    'edit, take back, add and bought delete each undo in one step',
    () async {
      final id = await addPhone();
      final edit = await env.history.runUndoable(
        () => env.wishes.editWish(id, name: 'Phone', priceMinor: 5000000),
      );
      expect((await env.wishes.wishById(id))!.name, 'Phone');
      expect(await env.history.undoAction(edit), isA<UndoApplied>());
      expect((await env.wishes.wishById(id))!.name, 'New phone');

      await env.wishes.setAside(id, 500000);
      final back = await env.history.runUndoable(
        () => env.wishes.takeBack(id, 200000),
      );
      expect((await env.wishes.planForWish(id)).savedMinor, 300000);
      expect(await env.history.undoAction(back), isA<UndoApplied>());
      expect((await env.wishes.planForWish(id)).savedMinor, 500000);

      final add = await env.history.runUndoable(
        () => env.wishes.addWish(
          name: 'Lamp',
          priceMinor: 100000,
          plan: 'amount',
          monthlyMinor: 10000,
        ),
      );
      expect(await env.wishes.wishes(), hasLength(2));
      expect(await env.history.undoAction(add), isA<UndoApplied>());
      expect(await env.wishes.wishes(), hasLength(1));
    },
  );

  test('old backup without wish tables restores and clears wishes', () async {
    await addPhone();
    expect(await env.wishes.wishes(), hasLength(1));
    final old = jsonEncode({
      'app': 'aurora',
      'version': ExportService.version,
      'data': {'tasks': <Object?>[]},
    });
    await RestoreService(env.db).restore(old);
    expect(await env.wishes.wishes(), isEmpty);
    expect(await env.db.select(env.db.wishEntries).get(), isEmpty);
  });

  test(
    'export includes wish tables and deleteEverything clears them',
    () async {
      final id = await addPhone(savedAlreadyMinor: 100000);
      await env.wishes.setAside(id, 200000);
      final data =
          (jsonDecode(await env.export.exportJson()) as Map)['data'] as Map;
      expect(data['wishes'], hasLength(1));
      expect(data['wishEntries'], hasLength(2));

      await env.db.deleteEverything();
      expect(await env.db.select(env.db.wishes).get(), isEmpty);
      expect(await env.db.select(env.db.wishEntries).get(), isEmpty);
    },
  );

  test('watchMonthBudget updates when money is set aside', () async {
    await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 2392000,
      categoryId: 'groceries',
    );
    final id = await addPhone();
    final next = await nextEmission(
      env.money.watchMonthBudget(),
      () => env.wishes.setAside(id, 400000),
    );
    expect(next.asideMinor, 400000);
    expect(next.leftMinor, 708000);
  });
}
