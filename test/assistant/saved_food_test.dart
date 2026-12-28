import 'package:aurora/agent/remote/src/output_parsing.dart'
    show understandPrompt;
import 'package:aurora/assistant/food_names.dart';
import 'package:aurora/assistant/request.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

RequestBuilder _builder(Env env) => RequestBuilder(
  db: env.db,
  ctx: env.ctx,
  tasks: env.tasks,
  memory: env.memory,
  settings: env.settings,
  money: env.money,
);

/// The full line for a Redbull saved by hand, as the barcode sheet does.
const String _redbullLine =
    'Snack: Redbull, 330 ml, 660 kcal, 0 g protein, 200 g carbs, 0 g fat';

Future<void> _redbull(Env env, {String day = '2025-12-22'}) =>
    env.food.createMeal(
      day: day,
      mealType: 'Snack',
      source: 'user',
      items: const <MealItemDraft>[
        MealItemDraft(name: 'Redbull, 330 ml', kcal: 660, carbsG: 200),
      ],
    );

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  test('a saved drink is sent in full when it is logged in Talk', () async {
    await _redbull(env);

    for (final String text in <String>[
      'Log redbull',
      'log red bull',
      'where did u get 150 cal for redbull',
    ]) {
      final request = await _builder(env).build(text);

      expect(request.data.foodToday, [_redbullLine], reason: text);
      expect(request.data.foodGoals, isNotEmpty, reason: text);
      final prompt = understandPrompt(request);
      expect(prompt, contains('food today:'), reason: text);
      expect(prompt, contains(_redbullLine), reason: text);
    }
  });

  test('servings multiply the numbers on the line', () async {
    await env.food.createMeal(
      day: '2025-12-22',
      mealType: 'Snack',
      items: const <MealItemDraft>[
        MealItemDraft(
          name: 'Redbull, 330 ml',
          kcal: 660,
          carbsG: 200,
          servings: 2,
        ),
      ],
    );

    final request = await _builder(env).build('log redbull');

    expect(request.data.foodToday, [
      'Snack: Redbull, 330 ml, 2 servings, 1320 kcal, 0 g protein, '
          '400 g carbs, 0 g fat',
    ]);
  });

  test('an empty meal type is called Meal', () async {
    await env.food.createMeal(
      day: '2025-12-22',
      items: const <MealItemDraft>[
        MealItemDraft(name: 'Eggs', kcal: 90, proteinG: 6.5, fatG: 6.25),
      ],
    );

    final request = await _builder(env).build('I ate eggs');

    expect(request.data.foodToday, [
      'Meal: Eggs, 90 kcal, 6.5 g protein, 0 g carbs, 6.3 g fat',
    ]);
  });

  test('an earlier day goes to foodBefore and never to foodToday', () async {
    await _redbull(env, day: '2025-12-20');

    final request = await _builder(env).build('log redbull');

    expect(request.data.foodToday, isEmpty);
    expect(request.data.foodBefore, [
      '2025-12-20: Redbull, 330 ml, 660 kcal, 0 g protein, 200 g carbs, '
          '0 g fat',
    ]);
    final prompt = understandPrompt(request);
    expect(prompt, contains('same food on earlier days:'));
    expect(prompt, isNot(contains('food today:')));
  });

  test('the newest earlier day comes first with one line per name', () async {
    await _redbull(env, day: '2025-12-10');
    await _redbull(env, day: '2025-12-15');

    final request = await _builder(env).build('log redbull');

    final lines = request.data.foodBefore;
    expect(lines, hasLength(1));
    expect(lines.single, startsWith('2025-12-15: Redbull, 330 ml'));
  });

  test('31 days back is not sent', () async {
    await _redbull(env, day: addDays('2025-12-22', -31));

    final request = await _builder(env).build('log redbull');

    expect(request.data.foodToday, isEmpty);
    expect(request.data.foodBefore, isEmpty);
  });

  test('a plain reminder still sends no food at all', () async {
    await _redbull(env);

    final request = await _builder(env).build('remind me to call Sam at 5');
    final prompt = understandPrompt(request);

    expect(request.data.foodToday, isEmpty);
    expect(request.data.foodBefore, isEmpty);
    expect(prompt, isNot(contains('food today:')));
    expect(prompt, isNot(contains('same food on earlier days:')));
  });

  test('a price question does not match a saved Rice', () async {
    await env.food.createMeal(
      day: '2025-12-22',
      mealType: 'Lunch',
      items: const <MealItemDraft>[
        MealItemDraft(name: 'Rice', kcal: 300, carbsG: 65),
      ],
    );

    final request = await _builder(env).build('what is the price of petrol');

    expect(request.data.foodToday, isEmpty);
    expect(request.data.foodBefore, isEmpty);
  });

  test('the prompt holds both blocks with their numbers', () async {
    await _redbull(env);
    await env.food.createMeal(
      day: '2025-12-18',
      mealType: 'Lunch',
      items: const <MealItemDraft>[
        MealItemDraft(name: 'Chicken momo', kcal: 250, proteinG: 12),
      ],
    );

    final request = await _builder(env).build('log redbull and momo');
    final prompt = understandPrompt(request);

    expect(prompt, contains('food today:'));
    expect(prompt, contains(_redbullLine));
    expect(prompt, contains('same food on earlier days:'));
    expect(
      prompt,
      contains('2025-12-18: Chicken momo, 250 kcal, 12 g protein, 0 g carbs'),
    );
    expect(prompt, contains('whether it was typed by hand, scanned or added'));
  });

  test('mentionsFood matches the saved names in Talk', () {
    const List<(String, String, bool)> table = <(String, String, bool)>[
      ('Log redbull', 'Redbull, 330 ml', true),
      ('log red bull', 'Redbull, 330 ml', true),
      ('redbull 330 ml', 'Redbull', true),
      ('where did u get 150 cal for redbull', 'Redbull, 330 ml', true),
      ('I had a red bull', 'Redbull', true),
      ('momo', 'Chicken momo', true),
      ('log chicken momo', 'Chicken momo', true),
      ('eggs', 'Eggs', true),
      ('EGGS', 'eggs', true),
      ('log rice', 'Rice', true),
      ('what is the price of petrol', 'Rice', false),
      ('redbull', 'Redbulls', false),
      ('log 7up', '7Up', true),
      ('log', 'Redbull, 330 ml', false),
      ('', 'Redbull', false),
      ('330 ml', 'Redbull, 330 ml', false),
      ('red', 'Redbull, 330 ml', false),
      ('log redbull', '', false),
      ('eat', 'The a', false),
    ];
    for (final (String text, String name, bool wanted) in table) {
      expect(mentionsFood(text, name), wanted, reason: '$text / $name');
    }
  });
}
