/// Wishlist: saving up for things without counting savings as spending.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';
import '../wish_math.dart' as math;
import '../wish_math.dart' show WishEntryValue, WishPlan;
import 'settings_repository.dart';

class WishRepository {
  WishRepository(this.db, this.ctx, this.settings);

  final AuroraDatabase db;
  final AppClock ctx;
  final SettingsRepository settings;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  String _now() => ctx.clock().toUtc().toIso8601String();

  String _month() => monthKey(ctx.today());

  // ------------------------------------------------------------------
  // Reading
  // ------------------------------------------------------------------

  Stream<List<Wish>> watchWishes() =>
      watchTables(db, [db.wishes, db.wishEntries], () async {
        final rows = await db.select(db.wishes).get();
        rows.sort((a, b) {
          final c = a.createdAtUtc.compareTo(b.createdAtUtc);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
        return rows;
      });

  Future<List<Wish>> wishes() async {
    final rows = await db.select(db.wishes).get();
    rows.sort((a, b) {
      final c = a.createdAtUtc.compareTo(b.createdAtUtc);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return rows;
  }

  Future<Wish?> wishById(String id) =>
      (db.select(db.wishes)..where((w) => w.id.equals(id))).getSingleOrNull();

  /// Oldest first. Two saved at the same moment keep the order they were
  /// added in.
  Future<List<WishEntry>> entriesForWish(String wishId) =>
      (db.select(db.wishEntries)
            ..where((e) => e.wishId.equals(wishId))
            ..orderBy([
              (e) => OrderingTerm.asc(e.madeAtUtc),
              (e) => OrderingTerm.asc(e.rowId),
            ]))
          .get();

  Future<List<WishEntry>> allEntries() =>
      (db.select(db.wishEntries)..orderBy([
            (e) => OrderingTerm.asc(e.madeAtUtc),
            (e) => OrderingTerm.asc(e.rowId),
          ]))
          .get();

  Stream<List<WishEntry>> watchEntries() =>
      watchTables(db, [db.wishEntries], allEntries);

  Future<WishPlan> planForWish(String wishId) async {
    final wish = await wishById(wishId);
    if (wish == null) throw StateError('wish $wishId is gone');
    return _plan(wish, await entriesForWish(wishId));
  }

  WishPlan _plan(Wish wish, List<WishEntry> entries) => math.calculateWishPlan(
    priceMinor: wish.priceMinor,
    plan: wish.plan,
    currentMonth: _month(),
    targetMonth: wish.targetMonth,
    monthlyMinor: wish.monthlyMinor,
    entries: [
      for (final e in entries)
        WishEntryValue(
          amountMinor: e.amountMinor,
          month: e.month,
          start: e.start,
        ),
    ],
  );

  // ------------------------------------------------------------------
  // Budget numbers
  // ------------------------------------------------------------------

  /// Money set aside for wishes in [month], corrections and bought wishes
  /// included, "Saved already" excluded.
  Future<int> aside(String month) async {
    final rows = await (db.select(
      db.wishEntries,
    )..where((e) => e.month.equals(month) & e.start.equals(false))).get();
    return rows.fold<int>(0, (a, e) => a + e.amountMinor);
  }

  Future<int> _budgetMinor() async {
    final cats = await db.select(db.categories).get();
    return cats
        .where((c) => c.kind == 'expense')
        .fold<int>(0, (a, c) => a + (c.monthlyLimitMinor ?? 0));
  }

  /// Average expense of the last three full months with data, or null until
  /// at least one full month exists. Income is excluded. The very first month
  /// counts only when it was recorded from its first days on.
  Future<int?> usualSpending() async {
    final txs = await (db.select(
      db.transactions,
    )..where((t) => t.kind.equals('expense'))).get();
    if (txs.isEmpty) return null;
    final first = txs
        .map((t) => t.day)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final byMonth = <String, int>{};
    for (final tx in txs) {
      final month = monthKey(tx.day);
      byMonth[month] = (byMonth[month] ?? 0) + tx.amountMinor;
    }
    if (int.parse(first.substring(8, 10)) > 5) byMonth.remove(monthKey(first));
    return math.usualSpendingMinor(byMonth, currentMonth: _month());
  }

  /// Monthly room for one wish after usual spending and the other unbought
  /// wishes. Passing [wishId] leaves that wish's own need out.
  Future<int> roomFor({String? wishId}) async {
    final budget = await _budgetMinor();
    final usual = await usualSpending();
    final others = <int>[];
    for (final wish in await wishes()) {
      if (wish.doneDay != null || wish.id == wishId) continue;
      final plan = _plan(wish, await entriesForWish(wish.id));
      others.add(plan.monthlyNeedMinor);
    }
    return math.roomForMinor(
      budgetMinor: budget,
      usualMinor: usual,
      otherMonthlyNeedsMinor: others,
    );
  }

  /// The smallest number of months in which [wishId] fits into the room it
  /// has left. Null when the room is zero or negative and money is still left.
  Future<int?> smallestMonthsToFit(String wishId) async {
    final wish = await wishById(wishId);
    if (wish == null) return null;
    final plan = _plan(wish, await entriesForWish(wishId));
    final room = await roomFor(wishId: wishId);
    return math.smallestMonthsToFit(plan.startOfMonthLeftMinor, room);
  }

  // ------------------------------------------------------------------
  // Writing
  // ------------------------------------------------------------------

  Future<Wish> addWish({
    required String name,
    required int priceMinor,
    required String plan,
    String? targetMonth,
    int? monthlyMinor,
    String note = '',
    int savedAlreadyMinor = 0,
    String who = 'user',
  }) => db.transaction(() async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError.value(name, 'name');
    if (priceMinor <= 0) throw ArgumentError.value(priceMinor, 'priceMinor');
    final normalized = _normalizePlan(
      plan: plan,
      targetMonth: targetMonth,
      monthlyMinor: monthlyMinor,
    );
    final id = newId();
    final now = _now();
    await db
        .into(db.wishes)
        .insert(
          Wish(
            id: id,
            name: trimmed,
            priceMinor: priceMinor,
            plan: normalized.plan,
            targetMonth: normalized.targetMonth,
            monthlyMinor: normalized.monthlyMinor,
            note: note.trim(),
            createdAtUtc: now,
          ),
        );
    if (savedAlreadyMinor > 0) {
      await db
          .into(db.wishEntries)
          .insert(
            WishEntry(
              id: newId(),
              wishId: id,
              amountMinor: savedAlreadyMinor,
              month: _month(),
              day: ctx.today(),
              madeAtUtc: now,
              start: true,
            ),
          );
    }
    final after = {'wish:$id': await _snap.wish(id)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Wish added',
      before: const {},
      after: after,
    );
    return (await wishById(id))!;
  });

  Future<void> editWish(
    String wishId, {
    String? name,
    int? priceMinor,
    String? plan,
    String? targetMonth,
    int? monthlyMinor,
    String? note,
    String who = 'user',
  }) => db.transaction(() async {
    final old = await wishById(wishId);
    if (old == null) throw StateError('wish $wishId is gone');
    final before = {'wish:$wishId': await _snap.wish(wishId)};

    final newName = name == null ? old.name : name.trim();
    if (newName.isEmpty) throw ArgumentError.value(name, 'name');
    final newPrice = priceMinor ?? old.priceMinor;
    if (newPrice <= 0) throw ArgumentError.value(priceMinor, 'priceMinor');
    final newPlan = plan ?? old.plan;
    if (newPlan != 'time' && newPlan != 'amount') {
      throw ArgumentError.value(plan, 'plan');
    }

    final entries = await entriesForWish(wishId);
    final current = _plan(old, entries);
    final switched = newPlan != old.plan;

    String? newTargetMonth;
    int? newMonthlyMinor;
    if (newPlan == 'time') {
      newTargetMonth =
          targetMonth ??
          (switched
              ? math.wishAddMonths(_month(), current.months - 1)
              : old.targetMonth);
    } else {
      newMonthlyMinor =
          monthlyMinor ??
          (switched ? current.monthlyNeedMinor : old.monthlyMinor);
    }
    final normalized = _normalizePlan(
      plan: newPlan,
      targetMonth: newTargetMonth,
      monthlyMinor: newMonthlyMinor,
    );

    await (db.update(db.wishes)..where((w) => w.id.equals(wishId))).write(
      old
          .copyWith(
            name: newName,
            priceMinor: newPrice,
            plan: normalized.plan,
            targetMonth: Value<String?>(normalized.targetMonth),
            monthlyMinor: Value<int?>(normalized.monthlyMinor),
            note: note == null ? old.note : note.trim(),
          )
          .toCompanion(false),
    );
    final after = {'wish:$wishId': await _snap.wish(wishId)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Wish plan changed',
      before: before,
      after: after,
    );
  });

  Future<void> setAside(
    String wishId,
    int amountMinor, {
    String who = 'user',
  }) => db.transaction(() async {
    if (amountMinor <= 0) return;
    final wish = await wishById(wishId);
    if (wish == null) throw StateError('wish $wishId is gone');
    if (wish.doneDay != null) {
      throw StateError('wish $wishId is already bought');
    }
    final before = {'wish:$wishId': await _snap.wish(wishId)};
    await db
        .into(db.wishEntries)
        .insert(
          WishEntry(
            id: newId(),
            wishId: wishId,
            amountMinor: amountMinor,
            month: _month(),
            day: ctx.today(),
            madeAtUtc: _now(),
            start: false,
          ),
        );
    final after = {'wish:$wishId': await _snap.wish(wishId)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Set aside for ${wish.name}',
      before: before,
      after: after,
    );
  });

  Future<void> takeBack(
    String wishId,
    int amountMinor, {
    String who = 'user',
  }) => db.transaction(() async {
    if (amountMinor <= 0) return;
    final wish = await wishById(wishId);
    if (wish == null) throw StateError('wish $wishId is gone');
    final entries = await entriesForWish(wishId);
    final saved = math.wishSavedMinor([
      for (final e in entries)
        WishEntryValue(
          amountMinor: e.amountMinor,
          month: e.month,
          start: e.start,
        ),
    ]);
    final taken = amountMinor > saved ? saved : amountMinor;
    if (taken <= 0) return;
    final before = {'wish:$wishId': await _snap.wish(wishId)};
    await db
        .into(db.wishEntries)
        .insert(
          WishEntry(
            id: newId(),
            wishId: wishId,
            amountMinor: -taken,
            month: _month(),
            day: ctx.today(),
            madeAtUtc: _now(),
            start: false,
          ),
        );
    final after = {'wish:$wishId': await _snap.wish(wishId)};
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: 'Took back from ${wish.name}',
      before: before,
      after: after,
    );
  });

  /// Delete an unbought wish and bring everything saved from budgets back into
  /// this month. A bought wish only gets its current month's aside restored.
  Future<void> deleteWish(String wishId, {String who = 'user'}) =>
      db.transaction(() async {
        final wish = await wishById(wishId);
        if (wish == null) return;
        final entries = await entriesForWish(wishId);
        final values = [
          for (final e in entries)
            WishEntryValue(
              amountMinor: e.amountMinor,
              month: e.month,
              start: e.start,
            ),
        ];
        final thisMonth = math.wishAsideMinor(values, _month());
        final fromBudgets = values
            .where((e) => !e.start)
            .fold<int>(0, (a, e) => a + e.amountMinor);
        // Below zero means "Saved already" money was taken back earlier. That
        // money is in the budget now and stays there.
        final correction = wish.doneDay == null
            ? thisMonth - (fromBudgets < 0 ? 0 : fromBudgets)
            : thisMonth;
        await _deleteWithCorrection(
          wish,
          correction,
          who: who,
          summary: wish.doneDay == null
              ? 'Wish deleted'
              : 'Bought wish removed',
        );
      });

  /// Remove a bought wish from the list without changing this month's budget.
  Future<void> removeBoughtWish(String wishId, {String who = 'user'}) =>
      db.transaction(() async {
        final wish = await wishById(wishId);
        if (wish == null) return;
        if (wish.doneDay == null) {
          throw StateError('wish $wishId is not bought');
        }
        final entries = await entriesForWish(wishId);
        final values = [
          for (final e in entries)
            WishEntryValue(
              amountMinor: e.amountMinor,
              month: e.month,
              start: e.start,
            ),
        ];
        final thisMonth = math.wishAsideMinor(values, _month());
        await _deleteWithCorrection(
          wish,
          thisMonth,
          who: who,
          summary: 'Bought wish removed',
        );
      });

  Future<void> _deleteWithCorrection(
    Wish wish,
    int correction, {
    required String who,
    required String summary,
  }) async {
    final before = <String, Object?>{
      'wish:${wish.id}': await _snap.wish(wish.id),
    };
    String? correctionId;
    if (correction != 0) {
      correctionId = newId();
      before['wishEntry:$correctionId'] = null;
      await db
          .into(db.wishEntries)
          .insert(
            WishEntry(
              id: correctionId,
              wishId: null,
              amountMinor: correction,
              month: _month(),
              day: ctx.today(),
              madeAtUtc: _now(),
              start: false,
            ),
          );
    }
    await (db.delete(db.wishes)..where((w) => w.id.equals(wish.id))).go();
    final after = <String, Object?>{
      'wish:${wish.id}': null,
      if (correctionId != null)
        'wishEntry:$correctionId': await _snap.wishEntry(correctionId),
    };
    await _recorder.record(
      who: who,
      kind: 'money',
      summary: summary,
      before: before,
      after: after,
    );
  }

  /// Mark [wishId] bought for [paidMinor]. Savings already set aside are not
  /// an expense again: only the part above them becomes one, and money left
  /// over goes back into this month's budget as a negative entry.
  Future<void> buyWish(String wishId, int paidMinor, {String who = 'user'}) =>
      db.transaction(() async {
        if (paidMinor < 0) throw ArgumentError.value(paidMinor, 'paidMinor');
        final wish = await wishById(wishId);
        if (wish == null) throw StateError('wish $wishId is gone');
        if (wish.doneDay != null) {
          throw StateError('wish $wishId is already bought');
        }

        final entries = await entriesForWish(wishId);
        final saved = math.wishSavedMinor([
          for (final e in entries)
            WishEntryValue(
              amountMinor: e.amountMinor,
              month: e.month,
              start: e.start,
            ),
        ]);
        final before = <String, Object?>{
          'wish:$wishId': await _snap.wish(wishId),
        };

        String? txId;
        if (paidMinor > saved) {
          final category = await _funOrFallbackCategory();
          txId = newId();
          before['transaction:$txId'] = null;
          await db
              .into(db.transactions)
              .insert(
                MoneyTransaction(
                  id: txId,
                  day: ctx.today(),
                  kind: 'expense',
                  amountMinor: paidMinor - saved,
                  categoryId: category,
                  note: wish.name,
                  source: 'wish',
                  createdAtUtc: _now(),
                ),
              );
        } else if (paidMinor < saved) {
          await db
              .into(db.wishEntries)
              .insert(
                WishEntry(
                  id: newId(),
                  wishId: wishId,
                  amountMinor: -(saved - paidMinor),
                  month: _month(),
                  day: ctx.today(),
                  madeAtUtc: _now(),
                  start: false,
                ),
              );
        }

        await (db.update(db.wishes)..where((w) => w.id.equals(wishId))).write(
          wish
              .copyWith(
                doneDay: Value<String?>(ctx.today()),
                paidMinor: Value<int?>(paidMinor),
                expenseTransactionId: Value<String?>(txId),
              )
              .toCompanion(false),
        );
        final after = <String, Object?>{
          'wish:$wishId': await _snap.wish(wishId),
          if (txId != null) 'transaction:$txId': await _snap.transaction(txId),
        };
        await _recorder.record(
          who: who,
          kind: 'money',
          summary: 'Bought ${wish.name}',
          before: before,
          after: after,
        );
      });

  Future<String?> _funOrFallbackCategory() async {
    final cats = await (db.select(
      db.categories,
    )..where((c) => c.kind.equals('expense'))).get();
    for (final c in cats) {
      if (c.id == 'fun') return c.id;
    }
    for (final c in cats) {
      if (c.name.trim().toLowerCase() == 'other') return c.id;
    }
    return null;
  }

  ({String plan, String? targetMonth, int? monthlyMinor}) _normalizePlan({
    required String plan,
    String? targetMonth,
    int? monthlyMinor,
  }) {
    if (plan == 'time') {
      if (targetMonth == null || !_isMonth(targetMonth)) {
        throw ArgumentError.value(targetMonth, 'targetMonth');
      }
      return (plan: 'time', targetMonth: targetMonth, monthlyMinor: null);
    }
    if (plan == 'amount') {
      if (monthlyMinor == null || monthlyMinor <= 0) {
        throw ArgumentError.value(monthlyMinor, 'monthlyMinor');
      }
      return (plan: 'amount', targetMonth: null, monthlyMinor: monthlyMinor);
    }
    throw ArgumentError.value(plan, 'plan');
  }

  static bool _isMonth(String value) =>
      RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value);
}
