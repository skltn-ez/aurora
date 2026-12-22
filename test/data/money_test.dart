import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9)); // Dec has 31 days
  });

  tearDown(() => env.close());

  test('defaults seed the design categories with limits', () async {
    final cats = await env.money.categories();
    expect(cats, hasLength(9));
    final groceries = cats.firstWhere((c) => c.id == 'groceries');
    expect(groceries.monthlyLimitMinor, 1200000); // Rs 12,000
    final salary = cats.firstWhere((c) => c.id == 'salary');
    expect(salary.kind, 'income');
    expect(salary.monthlyLimitMinor, isNull);
  });

  test('cash formats minor units', () async {
    expect(await env.money.cash(145000), 'Rs 1,450');
    expect(await env.money.cash(99), 'Rs 0.99');
    expect(await env.money.cash(250050), 'Rs 2,500.50');
    expect(await env.money.cash(-2500), '-Rs 25');
  });

  test('month budget: limits, spend and left-per-day', () async {
    await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 100000, // Rs 1,000 groceries
      categoryId: 'groceries',
      note: 'Weekly shop',
    );
    await env.money.addTransaction(
      day: '2025-12-11',
      kind: 'income',
      amountMinor: 2500000, // salary, does not count as spend
      categoryId: 'salary',
    );
    await env.money.addTransaction(
      day: '2025-12-12',
      kind: 'expense',
      amountMinor: 5000,
      categoryId: 'fun',
    );

    final budget = await env.money.monthBudget('2025-12');
    expect(budget.month, '2025-12');
    expect(budget.budgetMinor, 3500000); // 12000+6000+4000+8000+5000 Rs
    expect(budget.spentMinor, 105000);
    expect(budget.leftMinor, 3395000);
    expect(budget.daysLeft, 10); // Dec 22..31 inclusive
    expect(budget.perDayMinor, 339500); // 33950 Rs/day
    final groceries = budget.categories.firstWhere(
      (c) => c.category.id == 'groceries',
    );
    expect(groceries.spentMinor, 100000);
    expect(groceries.limitMinor, 1200000);

    // A different month starts fresh: full budget, all days left.
    final jan = await env.money.monthBudget('2026-01');
    expect(jan.spentMinor, 0);
    expect(jan.daysLeft, 31);
    expect(jan.perDayMinor, 3500000 ~/ 31);
  });

  test('weekly spend bars sum expenses per day in major units', () async {
    await env.money.addTransaction(
      day: '2025-12-22',
      kind: 'expense',
      amountMinor: 12345,
      note: 'Lunch',
    );
    await env.money.addTransaction(
      day: '2025-12-22',
      kind: 'income',
      amountMinor: 99999, // income is not spending
    );
    final bars = await env.money.watchWeeklySpend().first;
    expect(bars, hasLength(7));
    expect(bars.last.day, '2025-12-22');
    expect(bars.last.amount, 123.45);
    expect(bars.take(6).every((b) => b.amount == 0), isTrue);
  });

  test('deleting a category moves its spending to fun', () async {
    await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 4200,
      categoryId: 'travel',
    );
    await env.money.deleteCategory('travel');
    final txs = await env.money.watchTransactions().first;
    expect(txs.single.categoryId, 'fun');
    expect((await env.money.categoryById('travel')), isNull);
  });

  test(
    'payBill settles bill, writes expense and finishes linked task',
    () async {
      final task = await env.tasks.createTask(
        title: 'Pay electricity',
        day: '2025-12-22',
      );
      final bill = await env.money.addBill(
        title: 'Electricity',
        amountMinor: 180000, // Rs 1,800
        dueDay: '2025-12-25',
        taskId: task.id,
      );

      await env.money.payBill(bill.id);

      final paid = (await env.db.select(env.db.bills).get()).single;
      expect(paid.settled, isTrue);
      expect(paid.settledAtUtc, isNotNull);

      final txs = await env.money.watchTransactions().first;
      final tx = txs.singleWhere((t) => t.source == 'bill');
      expect(tx.kind, 'expense');
      expect(tx.amountMinor, 180000);
      expect(tx.categoryId, 'bills');
      expect(tx.note, 'Electricity bill');
      expect(tx.day, '2025-12-22');

      final done = await env.db.select(env.db.tasks).get();
      expect(done.single.done, isTrue);

      // All three writes are one change; undo reverts all three.
      final result = await env.history.undoLatest();
      expect(result, isA<UndoApplied>());

      final reverted = (await env.db.select(env.db.bills).get()).single;
      expect(reverted.settled, isFalse);
      expect(reverted.settledAtUtc, isNull);
      expect(
        (await env.money.watchTransactions().first).where(
          (t) => t.source == 'bill',
        ),
        isEmpty,
      );
      final taskAfter = (await env.db.select(env.db.tasks).get()).single;
      expect(taskAfter.done, isFalse);
    },
  );

  test(
    'updateTransaction edits in place, keeping id, source and createdAt',
    () async {
      final tx = await env.money.addTransaction(
        day: '2025-12-10',
        kind: 'expense',
        amountMinor: 45000,
        note: 'Lunch',
        source: 'bill',
      );
      final changesBefore =
          (await env.db.select(env.db.changeLogs).get()).length;

      await env.money.updateTransaction(
        tx.copyWith(
          amountMinor: 125050,
          note: 'Lunch with friends',
          categoryId: const Value<String?>('out'),
        ),
      );

      // One logged change for the whole edit.
      final changes = await env.db.select(env.db.changeLogs).get();
      expect(changes, hasLength(changesBefore + 1));

      final after = await (env.db.select(
        env.db.transactions,
      )..where((t) => t.id.equals(tx.id))).getSingle();
      expect(after.id, tx.id);
      expect(after.amountMinor, 125050);
      expect(after.note, 'Lunch with friends');
      expect(after.categoryId, 'out');
      // The bill link and creation time survive the edit.
      expect(after.source, 'bill');
      expect(after.createdAtUtc, tx.createdAtUtc);
      expect(after.day, tx.day);

      // Undo restores the original row, links included.
      final result = await env.history.undoLatest();
      expect(result, isA<UndoApplied>());
      final reverted = await (env.db.select(
        env.db.transactions,
      )..where((t) => t.id.equals(tx.id))).getSingle();
      expect(reverted.amountMinor, 45000);
      expect(reverted.note, 'Lunch');
      expect(reverted.categoryId, isNull);
      expect(reverted.source, 'bill');
      expect(reverted.createdAtUtc, tx.createdAtUtc);
    },
  );

  test('updateTransaction on a missing row throws', () async {
    final tx = await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 100,
    );
    await env.money.deleteTransaction(tx.id);
    await expectLater(
      env.money.updateTransaction(tx.copyWith(amountMinor: 200)),
      throwsStateError,
    );
  });

  test('undo works while change tracking is switched off', () async {
    await env.settings.setBool(SettingKeys.trackChanges, false);
    final tx = await env.money.addTransaction(
      day: '2025-12-10',
      kind: 'expense',
      amountMinor: 45000,
      note: 'Lunch',
    );

    final UndoableAction action = await env.history.runUndoable(
      () => env.money.deleteTransaction(tx.id),
    );
    expect((await env.money.watchTransactions().first), isEmpty);

    final UndoResult result = await env.history.undoAction(action);
    expect(result, isA<UndoApplied>());
    final restored = await env.money.watchTransactions().first;
    expect(restored.single.id, tx.id);
    expect(restored.single.note, 'Lunch');
  });

  test('paying an already-settled bill is a no-op', () async {
    final bill = await env.money.addBill(
      title: 'Water',
      amountMinor: 50000,
      dueDay: '2025-12-23',
    );
    await env.money.payBill(bill.id);
    await env.money.payBill(bill.id);
    final txs = await env.money.watchTransactions().first;
    expect(txs.where((t) => t.source == 'bill'), hasLength(1));
  });
}
