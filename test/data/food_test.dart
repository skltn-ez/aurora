import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });

  tearDown(() => env.close());

  test('meals store items and day/week totals multiply servings', () async {
    await env.food.createMeal(
      day: '2025-12-21',
      mealType: 'Dinner',
      items: const [
        MealItemDraft(
          name: 'Rice and curry',
          kcal: 600,
          proteinG: 20,
          carbsG: 80,
          fatG: 18,
          servings: 1.5,
        ),
        MealItemDraft(name: 'Water', kcal: 0),
      ],
    );
    await env.food.createMeal(
      day: '2025-12-22',
      mealType: 'Breakfast',
      items: const [MealItemDraft(name: 'Oats', kcal: 300, proteinG: 10)],
    );

    final monday = await env.food.totalsBetween('2025-12-22', '2025-12-22');
    expect(monday.kcal, 300);
    expect(monday.proteinG, 10);

    final week = await env.food.totalsBetween('2025-12-21', '2025-12-22');
    expect(week.kcal, 1200); // 600 * 1.5 servings + 300
    expect(week.proteinG, closeTo(40, 0.001)); // 20 * 1.5 + 10

    final bundles = await env.food.watchMealsOn('2025-12-21').first;
    expect(bundles.single.meal.mealType, 'Dinner');
    expect(bundles.single.items, hasLength(2));

    final bars = await env.food.watchWeekKcal().first;
    expect(bars, hasLength(7));
    expect(bars.last.day, '2025-12-22');
    expect(bars.last.amount, 300);
    expect(bars[bars.length - 2].amount, 900); // 600 kcal x 1.5 servings
  });

  test('servings and item edits change totals; delete cascades', () async {
    final meal = await env.food.createMeal(
      day: '2025-12-22',
      items: const [MealItemDraft(name: 'Soup', kcal: 200, proteinG: 5)],
    );
    final item = (await env.db.select(env.db.mealItems).get()).single;

    await env.food.setServings(item.id, 2);
    var totals = await env.food.totalsBetween('2025-12-22', '2025-12-22');
    expect(totals.kcal, 400);
    expect(totals.proteinG, 10);

    await env.food.updateItem(item.copyWith(name: 'Tomato soup'));
    final renamed = await env.food.watchMealsOn('2025-12-22').first;
    expect(renamed.single.items.single.name, 'Tomato soup');

    await env.food.deleteItem(item.id);
    totals = await env.food.totalsBetween('2025-12-22', '2025-12-22');
    expect(totals.kcal, 0);

    await env.food.addItems(meal.id, const [
      MealItemDraft(name: 'Bread', kcal: 80),
    ]);
    await env.food.deleteMeal(meal.id);
    final bundles = await env.food.watchMealsOn('2025-12-22').first;
    expect(bundles, isEmpty);
    final items = await env.db.select(env.db.mealItems).get();
    expect(items, isEmpty);
  });

  test('undo of a meal creation removes meal and items', () async {
    await env.food.createMeal(
      day: '2025-12-22',
      items: const [MealItemDraft(name: 'Salad', kcal: 150)],
    );
    final history = await env.history.watchHistory().first;
    final result = await env.history.undo(history.single.id);
    expect(result, isA<UndoApplied>());
    expect(await env.food.watchMealsOn('2025-12-22').first, isEmpty);
    expect(await env.db.select(env.db.mealItems).get(), isEmpty);
  });
}
