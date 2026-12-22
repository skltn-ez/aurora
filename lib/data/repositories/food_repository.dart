/// Meals and meal items, with day/week nutrition totals.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// What to put in a new meal item.
class MealItemDraft {
  const MealItemDraft({
    required this.name,
    this.kcal = 0,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.servings = 1,
  });

  final String name;
  final int kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double servings;
}

class FoodRepository {
  FoodRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  Future<Meal?> _mealById(String id) =>
      (db.select(db.meals)..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<List<MealItem>> _itemsOf(String mealId) => db
      .select(db.mealItems)
      .get()
      .then((all) => all.where((i) => i.mealId == mealId).toList());

  /// Create a meal with its items in one logged change.
  Future<Meal> createMeal({
    required String day,
    String mealType = '',
    String note = '',
    String source = 'user',
    List<MealItemDraft> items = const [],
    String who = 'user',
  }) => db.transaction(() async {
    final id = newId();
    final now = ctx.clock().toUtc().toIso8601String();
    await db
        .into(db.meals)
        .insert(
          Meal(
            id: id,
            day: day,
            // Screens match on 'Lunch', whoever adds the meal.
            mealType: mealType.isEmpty
                ? mealType
                : mealType[0].toUpperCase() + mealType.substring(1),
            note: note,
            source: source,
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
    for (final d in items) {
      await _insertItem(id, d);
    }
    final kcal = await _mealKcal(id);
    final after = {'meal:$id': await _snap.meal(id)};
    await _recorder.record(
      who: who,
      kind: 'food',
      summary: 'Added ${_firstItemName(items)}, $kcal kcal',
      before: const {},
      after: after,
    );
    return (await _mealById(id))!;
  });

  String _firstItemName(List<MealItemDraft> items) =>
      items.isEmpty ? 'a meal' : items.first.name;

  Future<void> _insertItem(String mealId, MealItemDraft d) => db
      .into(db.mealItems)
      .insert(
        MealItem(
          id: newId(),
          mealId: mealId,
          name: d.name,
          kcal: d.kcal,
          proteinG: d.proteinG,
          carbsG: d.carbsG,
          fatG: d.fatG,
          servings: d.servings,
        ),
      );

  Future<int> _mealKcal(String mealId) async {
    final items = await (db.select(
      db.mealItems,
    )..where((i) => i.mealId.equals(mealId))).get();
    return items.fold<int>(0, (a, i) => a + (i.kcal * i.servings).round());
  }

  /// Add items to an existing meal.
  Future<void> addItems(
    String mealId,
    List<MealItemDraft> items, {
    String who = 'user',
  }) => db.transaction(() async {
    final meal = await _mealById(mealId);
    if (meal == null) throw StateError('meal $mealId is gone');
    final before = {'meal:$mealId': await _snap.meal(mealId)};
    for (final d in items) {
      await _insertItem(mealId, d);
    }
    final kcal = await _mealKcal(mealId);
    final after = {'meal:$mealId': await _snap.meal(mealId)};
    await _recorder.record(
      who: who,
      kind: 'food',
      summary: 'Added ${_firstItemName(items)}, $kcal kcal',
      before: before,
      after: after,
    );
  });

  /// Change servings of one item.
  Future<void> setServings(
    String itemId,
    double servings, {
    String who = 'user',
  }) => _itemChange(itemId, (i) => i.copyWith(servings: servings), who);

  /// Rename or re-portion one item.
  Future<void> updateItem(MealItem item, {String who = 'user'}) =>
      _itemChange(item.id, (_) => item, who);

  Future<void> _itemChange(
    String itemId,
    MealItem Function(MealItem) change,
    String who,
  ) => db.transaction(() async {
    final item = await (db.select(
      db.mealItems,
    )..where((i) => i.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    final target = 'meal:${item.mealId}';
    final before = {target: await _snap.meal(item.mealId)};
    final updated = change(item);
    await (db.update(
      db.mealItems,
    )..where((i) => i.id.equals(itemId))).write(updated.toCompanion(false));
    final kcal = await _mealKcal(item.mealId);
    final after = {target: await _snap.meal(item.mealId)};
    await _recorder.record(
      who: who,
      kind: 'food',
      summary: 'Changed ${updated.name} to $kcal kcal',
      before: before,
      after: after,
    );
  });

  Future<void> deleteItem(String itemId, {String who = 'user'}) =>
      db.transaction(() async {
        final item = await (db.select(
          db.mealItems,
        )..where((i) => i.id.equals(itemId))).getSingleOrNull();
        if (item == null) return;
        final target = 'meal:${item.mealId}';
        final before = {target: await _snap.meal(item.mealId)};
        await (db.delete(db.mealItems)..where((i) => i.id.equals(itemId))).go();
        final after = {target: await _snap.meal(item.mealId)};
        await _recorder.record(
          who: who,
          kind: 'food',
          summary: '${item.name} removed',
          before: before,
          after: after,
        );
      });

  /// Replace a meal's fields (day, type, note).
  Future<void> updateMeal(Meal meal, {String who = 'user'}) =>
      db.transaction(() async {
        final target = 'meal:${meal.id}';
        final before = {target: await _snap.meal(meal.id)};
        await (db.update(db.meals)..where((m) => m.id.equals(meal.id))).write(
          meal
              .copyWith(updatedAtUtc: ctx.clock().toUtc().toIso8601String())
              .toCompanion(false),
        );
        final after = {target: await _snap.meal(meal.id)};
        await _recorder.record(
          who: who,
          kind: 'food',
          summary: 'Edited ${meal.mealType.isEmpty ? 'a meal' : meal.mealType}',
          before: before,
          after: after,
        );
      });

  Future<void> deleteMeal(String mealId, {String who = 'user'}) =>
      db.transaction(() async {
        final meal = await _mealById(mealId);
        if (meal == null) return;
        final target = 'meal:$mealId';
        final before = {target: await _snap.meal(mealId)};
        await (db.delete(db.meals)..where((m) => m.id.equals(mealId))).go();
        await _recorder.record(
          who: who,
          kind: 'food',
          summary: '${meal.mealType.isEmpty ? 'Meal' : meal.mealType} deleted',
          before: before,
          after: {target: null},
        );
      });

  /// Meals with their items for one day.
  Stream<List<MealBundle>> watchMealsOn(String day) =>
      watchTables(db, [db.meals, db.mealItems], () async {
        final meals =
            await (db.select(db.meals)
                  ..where((m) => m.day.equals(day))
                  ..orderBy([(m) => OrderingTerm.asc(m.createdAtUtc)]))
                .get();
        final out = <MealBundle>[];
        for (final m in meals) {
          out.add(MealBundle(meal: m, items: await _itemsOf(m.id)));
        }
        return out;
      });

  /// Nutrition totals for one day.
  Stream<FoodTotals> watchDayTotals(String day) =>
      watchTables(db, [db.meals, db.mealItems], () => _totals(day, day));

  /// Nutrition totals for the 7 days ending today (oldest first).
  Stream<List<DayAmount>> watchWeekKcal() =>
      watchTables(db, [db.meals, db.mealItems], () async {
        final today = ctx.today();
        final out = <DayAmount>[];
        for (var i = 6; i >= 0; i--) {
          final d = addDays(today, -i);
          final totals = await _totals(d, d);
          out.add(DayAmount(day: d, amount: totals.kcal));
        }
        return out;
      });

  /// Nutrition totals across [fromDay]..[toDay] inclusive.
  Future<FoodTotals> totalsBetween(String fromDay, String toDay) =>
      _totals(fromDay, toDay);

  Future<FoodTotals> _totals(String fromDay, String toDay) async {
    final meals =
        await (db.select(db.meals)..where(
              (m) =>
                  (m.day.isBiggerThanValue(fromDay) | m.day.equals(fromDay)) &
                  (m.day.isSmallerThanValue(toDay) | m.day.equals(toDay)),
            ))
            .get();
    if (meals.isEmpty) return const FoodTotals.zero();
    final ids = meals.map((m) => m.id).toList();
    final items = await (db.select(
      db.mealItems,
    )..where((i) => i.mealId.isIn(ids))).get();
    var kcal = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final i in items) {
      kcal += i.kcal * i.servings;
      p += i.proteinG * i.servings;
      c += i.carbsG * i.servings;
      f += i.fatG * i.servings;
    }
    return FoodTotals(kcal: kcal, proteinG: p, carbsG: c, fatG: f);
  }
}
