import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/photo_foods.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// An A B A B food photo: one plate of momos with chutney, listed twice.
String repeatedFoodPhotoJson() => jsonEncode(<String, Object?>{
  'kind': 'food',
  'meal_type': 'lunch',
  'portion': 'One plate',
  'confidence': 0.8,
  'note': '',
  'items': <Object?>[
    <String, Object?>{
      'name': 'steamed momos',
      'quantity': 1,
      'kcal': 360,
      'protein': 12,
      'carbs': 52,
      'fat': 10,
    },
    <String, Object?>{
      'name': 'red chili chutney',
      'quantity': 1,
      'kcal': 30,
      'protein': 1,
      'carbs': 4,
      'fat': 1,
    },
    <String, Object?>{
      'name': 'steamed momos',
      'quantity': 1,
      'kcal': 360,
      'protein': 12,
      'carbs': 52,
      'fat': 10,
    },
    <String, Object?>{
      'name': 'red chili chutney',
      'quantity': 1,
      'kcal': 30,
      'protein': 1,
      'carbs': 4,
      'fat': 1,
    },
  ],
});

MealItem food(
  String name, {
  double quantity = 1,
  double? kcal = 100,
  double? protein = 1,
  double? carbs = 2,
  double? fat = 3,
}) => MealItem(
  name: name,
  quantity: quantity,
  kcal: kcal,
  protein: protein,
  carbs: carbs,
  fat: fat,
);

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  group('eachFoodOnce', () {
    test('A B A B keeps one block of two foods', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[
        food('Steamed momos', kcal: 360),
        food('Red chili chutney', kcal: 30),
        food('Steamed momos', kcal: 360),
        food('Red chili chutney', kcal: 30),
      ]);

      expect(once.map((MealItem i) => i.name), <String>[
        'Steamed momos',
        'Red chili chutney',
      ]);
      expect(once.fold<double>(0, (double a, MealItem i) => a + i.kcal!), 390);
    });

    test('three blocks keep one block of three foods', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[
        food('egg'),
        food('rice'),
        food('dal'),
        food('egg'),
        food('rice'),
        food('dal'),
        food('egg'),
        food('rice'),
        food('dal'),
      ]);

      expect(once.map((MealItem i) => i.name), <String>['egg', 'rice', 'dal']);
      expect(once, hasLength(3));
    });

    test('two equal eggs become one row with double values', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[
        food('egg', kcal: 70, protein: 6, carbs: 0, fat: 5),
        food(' egg ', kcal: 70, protein: 6, carbs: 0, fat: 5),
      ]);

      expect(once, hasLength(1));
      expect(once.single.name, 'egg');
      expect(once.single.quantity, 2);
      expect(once.single.kcal, 140);
      expect(once.single.protein, 12);
      expect(once.single.carbs, 0);
      expect(once.single.fat, 10);
    });

    test('an unknown nutrient stays unknown when rows are joined', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[
        food('dal', kcal: 120, protein: null),
        food('dal', kcal: 120, protein: null),
      ]);

      expect(once, hasLength(1));
      expect(once.single.kcal, 240);
      expect(once.single.protein, isNull);
    });

    test('the same name with different numbers stays two rows', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[
        food('naan', kcal: 220),
        food('naan', kcal: 300),
        food('naan', kcal: 220, quantity: 2),
      ]);

      expect(once, hasLength(3));
    });

    test('one item comes back as itself', () {
      final List<MealItem> once = eachFoodOnce(<MealItem>[food('rice')]);

      expect(once, hasLength(1));
      expect(once.single.name, 'rice');
    });

    test('an empty list stays empty', () {
      expect(eachFoodOnce(const <MealItem>[]), isEmpty);
    });
  });

  group('mealTitle', () {
    test('one name', () {
      expect(mealTitle(<String>['steamed momos']), 'Steamed momos');
    });

    test('two names', () {
      expect(
        mealTitle(<String>['steamed momos', 'red chili chutney']),
        'Steamed momos and red chili chutney',
      );
    });

    test('four names count the rest', () {
      expect(
        mealTitle(<String>['rice', 'dal', 'spinach', 'yogurt']),
        'Rice, dal and 2 more',
      );
    });

    test('repeats are left out, in any case', () {
      expect(mealTitle(<String>['Rice', 'dal', 'RICE']), 'Rice and dal');
    });

    test('a name is cut before a bracket or comma', () {
      expect(
        mealTitle(<String>['dal (lentil soup)', 'rice, boiled']),
        'Dal and rice',
      );
    });

    test('a name starting with a bracket keeps the whole name', () {
      expect(mealTitle(<String>['(house) momos']), '(house) momos');
    });
  });

  test('the assistant photo path lists each food once', () async {
    final ai = FakeAi()..script.add(claudeText(repeatedFoodPhotoJson()));
    final Rig rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    final PhotoAnswer answer = await rig.engine.readPhoto(
      Uint8List.fromList(sampleJpeg()),
      PhotoSubject.food,
    );

    expect(answer, isA<FoodFound>());
    final FoodFound found = answer as FoodFound;
    expect(found.name, 'Steamed momos and red chili chutney');
    expect(found.parts, hasLength(2));
    expect(
      found.parts.fold<double>(0, (double a, FoodPart p) => a + p.kcal),
      390,
    );
  });
}
