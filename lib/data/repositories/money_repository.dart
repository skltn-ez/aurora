/// Money: categories with monthly limits, transactions in minor units, the
/// month budget, and bills linked to tasks.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../models.dart';
import '../settings_keys.dart';
import '../snapshots.dart';
import 'settings_repository.dart';
import '../time.dart';
import '../watch.dart';

class MoneyRepository {
  MoneyRepository(this.db, this.ctx, this.settings);

  final AuroraDatabase db;
  final AppClock ctx;
  final SettingsRepository settings;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  Future<String> _currency() async =>
      await settings.getString(SettingKeys.currency) ?? 'Rs';

  /// `Rs 1,450` style text for the Analytics sentence.
  Future<String> cash(int minor) async {
    final cur = await _currency();
    final negative = minor < 0;
    final abs = minor.abs();
    final major = abs ~/ 100;
    final rest = abs % 100;
    final grouped = major.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    final amount = rest == 0
        ? grouped
        : '$grouped.${rest.toString().padLeft(2, '0')}';
    return '${negative ? '-' : ''}$cur $amount';
  }

  // ------------------------------------------------------------------
  // Categories
  // ------------------------------------------------------------------

  Stream<List<Category>> watchCategories() => watchTables(
    db,
    [db.categories],
    () =>
        (db.select(db.categories)..orderBy([
              (c) => OrderingTerm.asc(c.kind),
              (c) => OrderingTerm.asc(c.position),
            ]))
            .get(),
  );

  Future<List<Category>> categories() =>
      (db.select(db.categories)..orderBy([
            (c) => OrderingTerm.asc(c.kind),
            (c) => OrderingTerm.asc(c.position),
          ]))
          .get();

  Future<Category?> categoryById(String id) => (db.select(
    db.categories,
  )..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<Category> createCategory({
    required String name,
    required String kind,
    int? monthlyLimitMinor,
    bool builtin = false,
    String who = 'user',
  }) => db.transaction(() async {
    final id = kind == 'income' && name.isNotEmpty
        ? _uniqueIncomeId(name)
        : newId();
    final all = await categories();
    final position = all.where((c) => c.kind == kind).length;
    await db
        .into(db.categories)
        .insert(
          Category(
            id: id,
            name: name,
            kind: kind,
            monthlyLimitMinor: monthlyLimitMinor,
            builtin: builtin,
            position: position,
          ),
        );
    final after = {'category:$id': await _snap.category(id)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: '$name category added',
      before: const {},
      after: after,
    );
    return (await categoryById(id))!;
  });

  String _uniqueIncomeId(String name) {
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .replaceAll(RegExp(r'^own'), '');
    return 'own${newId().substring(0, 8)}${slug.isEmpty ? '' : '_$slug'}';
  }

  /// Update a category (name, kind, monthly limit).
  Future<void> updateCategory(
    Category category, {
    String who = 'user',
  }) => db.transaction(() async {
    final target = 'category:${category.id}';
    final before = {target: await _snap.category(category.id)};
    final old = await categoryById(category.id);
    if (old == null) throw StateError('category ${category.id} is gone');
    // Nothing to save, so nothing to write down either.
    if (old == category) return;
    String summary;
    if (old.monthlyLimitMinor != category.monthlyLimitMinor &&
        category.monthlyLimitMinor != null) {
      summary =
          '${category.name} limit changed to ${await cash(category.monthlyLimitMinor!)}';
    } else {
      summary = old.name != category.name
          ? '${old.name} renamed to ${category.name}'
          : old.monthlyLimitMinor != category.monthlyLimitMinor
          ? '${category.name} limit removed'
          : '${category.name} changed';
    }
    await (db.update(db.categories)..where((c) => c.id.equals(category.id)))
        .write(category.toCompanion(false));
    final after = {target: await _snap.category(category.id)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: summary,
      before: before,
      after: after,
    );
  });

  /// Delete a category. Its expense transactions move to 'fun' when that
  /// category exists (the design's rule), else they keep a null category.
  /// Income transactions never move into an expense category: they always
  /// end up uncategorized. Deleting 'fun' itself leaves everything
  /// uncategorized.
  Future<void> deleteCategory(String categoryId, {String who = 'user'}) =>
      db.transaction(() async {
        final cat = await categoryById(categoryId);
        if (cat == null) return;
        final target = 'category:$categoryId';
        final before = <String, Object?>{
          target: await _snap.category(categoryId),
        };
        final moved = await (db.select(
          db.transactions,
        )..where((t) => t.categoryId.equals(categoryId))).get();
        final fun = categoryId == 'fun'
            ? null
            : await (db.select(
                db.categories,
              )..where((c) => c.id.equals('fun'))).getSingleOrNull();
        String? newCatFor(MoneyTransaction tx) =>
            tx.kind == 'income' ? null : fun?.id;
        for (final tx in moved) {
          before['transaction:${tx.id}'] = await _snap.transaction(tx.id);
        }
        for (final tx in moved) {
          await (db.update(
            db.transactions,
          )..where((t) => t.id.equals(tx.id))).write(
            tx
                .copyWith(categoryId: Value<String?>(newCatFor(tx)))
                .toCompanion(false),
          );
        }
        await (db.delete(
          db.categories,
        )..where((c) => c.id.equals(categoryId))).go();
        final movedToFun = moved.any((tx) => newCatFor(tx) != null);
        final after = <String, Object?>{
          target: null,
          for (final tx in moved)
            'transaction:${tx.id}': await _snap.transaction(tx.id),
        };
        await _recorder.record(
          who: who,
          kind: 'money',
          summary: moved.isEmpty
              ? '${cat.name} removed'
              : movedToFun
              ? '${cat.name} removed, spending moved to ${fun!.name}'
              : '${cat.name} removed, spending uncategorized',
          before: before,
          after: after,
        );
      });

  // ------------------------------------------------------------------
  // Transactions
  // ------------------------------------------------------------------

  Stream<List<MoneyTransaction>> watchTransactions() => watchTables(db, [
    db.transactions,
  ], () => db.select(db.transactions).get());

  /// Transactions with day in [fromDay]..[toDay].
  Stream<List<MoneyTransaction>> watchTransactionsBetween(
    String fromDay,
    String toDay,
  ) => watchTables(db, [db.transactions], () async {
    final all = await db.select(db.transactions).get();
    return all
        .where(
          (t) => t.day.compareTo(fromDay) >= 0 && t.day.compareTo(toDay) <= 0,
        )
        .toList()
      ..sort((a, b) => b.day.compareTo(a.day));
  });

  Future<MoneyTransaction> addTransaction({
    required String day,
    required String kind, // 'income' or 'expense'
    required int amountMinor,
    String? categoryId,
    String note = '',
    String source = 'user',
    String who = 'user',
  }) => db.transaction(() async {
    final id = newId();
    await db
        .into(db.transactions)
        .insert(
          MoneyTransaction(
            id: id,
            day: day,
            kind: kind,
            amountMinor: amountMinor,
            categoryId: categoryId,
            note: note,
            source: source,
            createdAtUtc: ctx.clock().toUtc().toIso8601String(),
          ),
        );
    final cat = categoryId == null ? null : await categoryById(categoryId);
    final label = kind == 'income'
        ? (cat?.name ?? 'Income')
        : (cat?.name ?? 'Spending');
    final after = {'transaction:$id': await _snap.transaction(id)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Added $label, ${await cash(amountMinor)}',
      before: const {},
      after: after,
    );
    return (await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id))).getSingle());
  });

  /// Update a transaction in place. The row keeps its id, `source` (the
  /// bill link) and `createdAtUtc`, and the change log gets one row, so
  /// Undo restores exactly this edit.
  Future<void> updateTransaction(
    MoneyTransaction transaction, {
    String who = 'user',
  }) => db.transaction(() async {
    final target = 'transaction:${transaction.id}';
    final before = <String, Object?>{
      target: await _snap.transaction(transaction.id),
    };
    if (before[target] == null) {
      throw StateError('transaction ${transaction.id} is gone');
    }
    await (db.update(db.transactions)
          ..where((t) => t.id.equals(transaction.id)))
        .write(transaction.toCompanion(false));
    final cat = transaction.categoryId == null
        ? null
        : await categoryById(transaction.categoryId!);
    final label = transaction.kind == 'income'
        ? (cat?.name ?? 'Income')
        : (cat?.name ?? 'Spending');
    final after = <String, Object?>{
      target: await _snap.transaction(transaction.id),
    };
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: '$label changed, ${await cash(transaction.amountMinor)}',
      before: before,
      after: after,
    );
  });

  Future<void> deleteTransaction(String id, {String who = 'user'}) =>
      db.transaction(() async {
        final tx = await (db.select(
          db.transactions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (tx == null) return;
        final before = {'transaction:$id': await _snap.transaction(id)};
        await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
        await _recorder.record(
          who: who,
          kind: 'money',
          summary: 'Deleted ${tx.note.isEmpty ? 'a transaction' : tx.note}',
          before: before,
          after: <String, Object?>{'transaction:$id': null},
        );
      });

  // ------------------------------------------------------------------
  // Month budget and spending
  // ------------------------------------------------------------------

  /// `yyyy-MM` of a day key.
  static String monthOf(String day) => day.substring(0, 7);

  /// The current month's budget from the clock's today.
  Stream<MonthBudget> watchMonthBudget() => watchTables(db, [
    db.transactions,
    db.categories,
    db.wishEntries,
  ], () => monthBudget(ctx.today().substring(0, 7)));

  /// Budget for an arbitrary `yyyy-MM` month.
  Future<MonthBudget> monthBudget(String month) async {
    final from = '$month-01';
    final p = parseDay(from);
    final next = DateTime.utc(p.year, p.month + 1, 1);
    final to = '${next.year}-${next.month.toString().padLeft(2, '0')}-01';
    final cats = await categories();
    final expenseCats = cats.where((c) => c.kind == 'expense').toList();

    final txs =
        await (db.select(db.transactions)..where(
              (t) =>
                  (t.day.isBiggerThanValue(from) | t.day.equals(from)) &
                  (t.day.isSmallerThanValue(to) | t.day.equals(to)),
            ))
            .get();
    // `to` is the first of next month; the range check above is wrong for the
    // exclusive end, so filter precisely below.
    final inMonth = txs.where(
      (t) => t.day.compareTo(from) >= 0 && t.day.compareTo(to) < 0,
    );

    var spent = 0;
    final byCat = <String, int>{};
    for (final tx in inMonth) {
      if (tx.kind != 'expense') continue;
      spent += tx.amountMinor;
      if (tx.categoryId != null) {
        byCat[tx.categoryId!] = (byCat[tx.categoryId!] ?? 0) + tx.amountMinor;
      }
    }

    final budget = expenseCats.fold<int>(
      0,
      (a, c) => a + (c.monthlyLimitMinor ?? 0),
    );
    final entries = await (db.select(
      db.wishEntries,
    )..where((e) => e.month.equals(month) & e.start.equals(false))).get();
    final aside = entries.fold<int>(0, (a, e) => a + e.amountMinor);
    final left = budget - spent - aside;

    // Days left this month, today included (design: 10 on Dec 22).
    final today = ctx.today();
    int daysLeft;
    if (month == monthOf(today)) {
      final dim = daysInMonth(p.year, p.month);
      daysLeft = dim - int.parse(today.substring(8, 10)) + 1;
      if (daysLeft < 1) daysLeft = 1;
    } else if (month.compareTo(monthOf(today)) > 0) {
      daysLeft = daysInMonth(p.year, p.month);
    } else {
      daysLeft = 0;
    }

    return MonthBudget(
      month: month,
      budgetMinor: budget,
      spentMinor: spent,
      asideMinor: aside,
      leftMinor: left,
      daysLeft: daysLeft,
      perDayMinor: daysLeft > 0 ? left ~/ daysLeft : left,
      categories: [
        for (final c in expenseCats)
          CategorySpend(
            category: c,
            spentMinor: byCat[c.id] ?? 0,
            limitMinor: c.monthlyLimitMinor,
          ),
      ],
    );
  }

  /// Spending per expense category for the current month.
  Stream<List<CategorySpend>> watchSpendingByCategory() => watchTables(db, [
    db.transactions,
    db.categories,
  ], () async => (await monthBudget(monthOf(ctx.today()))).categories);

  /// Expense totals for the 7 days ending today (oldest first) — the Money
  /// bar chart in Insights.
  Stream<List<DayAmount>> watchWeeklySpend() =>
      watchTables(db, [db.transactions], () async {
        final today = ctx.today();
        final all = await db.select(db.transactions).get();
        final out = <DayAmount>[];
        for (var i = 6; i >= 0; i--) {
          final d = addDays(today, -i);
          final sum = all
              .where((t) => t.day == d && t.kind == 'expense')
              .fold<int>(0, (a, t) => a + t.amountMinor);
          out.add(DayAmount(day: d, amount: sum / 100));
        }
        return out;
      });

  // ------------------------------------------------------------------
  // Bills
  // ------------------------------------------------------------------

  Stream<List<Bill>> watchBills({bool unsettledOnly = false}) =>
      watchTables(db, [db.bills], () async {
        final q = db.select(db.bills);
        if (unsettledOnly) {
          q.where((b) => b.settled.equals(false));
        }
        return (q..orderBy([(b) => OrderingTerm.asc(b.dueDay)])).get();
      });

  Future<Bill> addBill({
    required String title,
    required int amountMinor,
    required String dueDay,
    String? taskId,
    String who = 'user',
  }) => db.transaction(() async {
    final id = newId();
    await db
        .into(db.bills)
        .insert(
          Bill(
            id: id,
            title: title,
            amountMinor: amountMinor,
            dueDay: dueDay,
            taskId: taskId,
            settled: false,
            createdAtUtc: ctx.clock().toUtc().toIso8601String(),
          ),
        );
    final after = {'bill:$id': await _snap.bill(id)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Added $title bill, ${await cash(amountMinor)}',
      before: const {},
      after: after,
    );
    return (await (db.select(
      db.bills,
    )..where((b) => b.id.equals(id))).getSingle());
  });

  /// Pay a bill: mark it settled, write the expense transaction and mark the
  /// linked task done — all in one change so Undo reverts all three.
  Future<void> payBill(
    String billId, {
    String who = 'user',
  }) => db.transaction(() async {
    final bill = await (db.select(
      db.bills,
    )..where((b) => b.id.equals(billId))).getSingleOrNull();
    if (bill == null || bill.settled) return;

    final before = <String, Object?>{'bill:$billId': await _snap.bill(billId)};
    final txId = newId();
    final billsCat = await (db.select(
      db.categories,
    )..where((c) => c.id.equals('bills'))).getSingleOrNull();
    final today = ctx.today();
    final now = ctx.clock().toUtc().toIso8601String();

    await db
        .into(db.transactions)
        .insert(
          MoneyTransaction(
            id: txId,
            day: today,
            kind: 'expense',
            amountMinor: bill.amountMinor,
            categoryId: billsCat?.id,
            note: '${bill.title} bill',
            source: 'bill',
            createdAtUtc: now,
          ),
        );
    before['transaction:$txId'] = null;

    var taskTouched = false;
    if (bill.taskId != null) {
      final task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(bill.taskId!))).getSingleOrNull();
      if (task != null) {
        final taskId = task.id;
        final repeats = repeatFromString(task.repeat) != RepeatRule.never;
        // A repeating task completes today's occurrence, not the task.
        if (repeats || !task.done) {
          before['task:$taskId'] = await _snap.task(taskId);
          if (repeats) {
            await db
                .into(db.taskCompletions)
                .insertOnConflictUpdate(
                  TaskCompletion(
                    taskId: taskId,
                    day: today,
                    done: true,
                    atUtc: now,
                  ).toCompanion(false),
                );
          } else {
            await (db.update(
              db.tasks,
            )..where((t) => t.id.equals(taskId))).write(
              task.copyWith(done: true, updatedAtUtc: now).toCompanion(false),
            );
          }
          taskTouched = true;
        }
      }
    }

    await (db.update(db.bills)..where((b) => b.id.equals(billId))).write(
      bill
          .copyWith(settled: true, settledAtUtc: Value<String?>(now))
          .toCompanion(false),
    );

    final after = <String, Object?>{
      'bill:$billId': await _snap.bill(billId),
      'transaction:$txId': await _snap.transaction(txId),
    };
    if (taskTouched) {
      after['task:${bill.taskId}'] = await _snap.task(bill.taskId!);
    }
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: '${bill.title} bill paid, ${await cash(bill.amountMinor)}',
      before: before,
      after: after,
    );
  });

  Future<void> deleteBill(String billId, {String who = 'user'}) =>
      db.transaction(() async {
        final bill = await (db.select(
          db.bills,
        )..where((b) => b.id.equals(billId))).getSingleOrNull();
        if (bill == null) return;
        final before = {'bill:$billId': await _snap.bill(billId)};
        await (db.delete(db.bills)..where((b) => b.id.equals(billId))).go();
        await _recorder.record(
          who: who,
          kind: 'money',
          summary: '${bill.title} bill removed',
          before: before,
          after: <String, Object?>{'bill:$billId': null},
        );
      });
}
