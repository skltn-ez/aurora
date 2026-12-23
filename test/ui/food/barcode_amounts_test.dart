import 'package:aurora/platform/barcode/barcode.dart';
import 'package:aurora/ui/food/barcode/barcode_amount.dart';
import 'package:flutter_test/flutter_test.dart';

FoodProduct _product({
  double? serving = 30,
  double? pack = 400,
  String unit = 'g',
  Nutriments? per100,
  Nutriments? perServing,
}) => FoodProduct(
  code: '4006381333931',
  name: 'Sample',
  unit: unit,
  servingGrams: serving,
  packGrams: pack,
  per100: per100,
  perServing: perServing,
);

void main() {
  test('per 100 g offers a serving, 100 g and the whole pack', () {
    final FoodProduct product = _product(
      per100: const Nutriments(kcal: 500, proteinG: 5, carbsG: 50, fatG: 20),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    expect(amounts.choices.map((BarcodeChoice c) => c.label), <String>[
      '1 serving (30 g)',
      '100 g',
      'Whole pack',
    ]);
    expect(amounts.gramsBased, isTrue);
    expect(amounts.ownFieldLabel, 'Your own amount (g)');
    expect(amounts.nutrientsOf(product, amounts.choices[0]).kcal, 150);
    expect(amounts.nutrientsOf(product, amounts.choices[1]).kcal, 500);
    expect(amounts.nutrientsOf(product, amounts.choices[2]).kcal, 2000);
  });

  test('a serving without its own calories takes them from per 100 g', () {
    final FoodProduct product = _product(
      per100: const Nutriments(kcal: 500, proteinG: 5),
      perServing: const Nutriments(proteinG: 2),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    final Nutriments one = amounts.nutrientsOf(product, amounts.choices[0]);
    expect(one.kcal, 150);
    expect(one.proteinG, 2);
    expect(one.fatG, isNull);
  });

  test('170 g of a 100 ml product uses millilitres', () {
    final FoodProduct product = _product(
      serving: 25,
      pack: 250,
      unit: 'ml',
      per100: const Nutriments(kcal: 40),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    expect(amounts.choices.first.label, '1 serving (25 ml)');
    expect(amounts.choices[1].label, '100 ml');
    final BarcodeChoice own = BarcodeChoice(
      kind: BarcodeChoiceKind.own,
      label: '',
      itemText: '',
    );
    expect(
      amounts.nutrientsOf(product, own, own: 170).kcal,
      closeTo(68, 0.001),
    );
    expect(amounts.ownItemText(170), '170 ml');
  });

  test('per-serving only offers servings, never 100 g', () {
    final FoodProduct product = _product(
      serving: 30,
      pack: 300,
      perServing: const Nutriments(kcal: 120, proteinG: 2),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    expect(amounts.choices.map((BarcodeChoice c) => c.label), <String>[
      '1 serving (30 g)',
      'Whole pack',
    ]);
    expect(amounts.gramsBased, isFalse);
    expect(amounts.ownFieldLabel, 'Your own amount (servings)');
    final BarcodeChoice own = BarcodeChoice(
      kind: BarcodeChoiceKind.own,
      label: '',
      itemText: '',
    );
    expect(amounts.nutrientsOf(product, own, own: 2).kcal, 240);
    expect(amounts.ownItemText(2), '2 servings');
  });

  test(
    'per-serving values without a serving weight still make one serving',
    () {
      final FoodProduct product = _product(
        serving: null,
        pack: null,
        perServing: const Nutriments(kcal: 90),
      );
      final BarcodeAmounts amounts = amountsFor(product);
      expect(amounts.choices.single.label, '1 serving');
      expect(amounts.choices.single.itemText, '1 serving');
    },
  );

  test('no weight conversion without a serving weight', () {
    final FoodProduct product = _product(
      serving: null,
      pack: 300,
      perServing: const Nutriments(kcal: 90),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    // The pack size is known but a serving weight is not, so the whole pack
    // cannot become a number of servings.
    expect(amounts.choices.map((BarcodeChoice c) => c.label), <String>[
      '1 serving',
    ]);
  });

  test('missing values stay missing in a portion', () {
    final FoodProduct product = _product(
      per100: const Nutriments(kcal: 500, fatG: 20),
    );
    final BarcodeAmounts amounts = amountsFor(product);
    final Nutriments serving = amounts.nutrientsOf(
      product,
      amounts.choices.first,
    );
    expect(serving.kcal, 150);
    expect(serving.proteinG, isNull);
    expect(serving.carbsG, isNull);
    expect(
      missingNutritionNote(serving),
      'Protein not listed, Carbs not listed',
    );
  });
}
