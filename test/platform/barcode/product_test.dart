import 'package:aurora/platform/barcode/barcode.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _product(Map<String, Object?> fields) => <String, Object?>{
  'product': fields,
};

void main() {
  test('reads text numbers, cleans the name and the pack', () {
    final FoodProduct? product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': '  Chocolate\n   spread  ',
        'brands': ' Sample brand ',
        'quantity': '400 g',
        'product_quantity': '400',
        'product_quantity_unit': 'g',
        'serving_size': '30 g',
        'serving_quantity': '30',
        'serving_quantity_unit': 'g',
        'nutriments': <String, Object?>{
          'energy-kcal_100g': '539',
          'proteins_100g': '6.3',
          'carbohydrates_100g': 57.5,
          'fat_100g': '30,9',
          'energy-kcal_serving': '162',
          'proteins_serving': '1.9',
        },
      }),
      code: '0123456789012',
    );

    expect(product, isNotNull);
    expect(product!.name, 'Chocolate spread');
    expect(product.brand, 'Sample brand');
    expect(product.packSize, '400 g');
    expect(product.packGrams, 400);
    expect(product.servingGrams, 30);
    expect(product.per100!.kcal, 539);
    expect(product.per100!.proteinG, 6.3);
    expect(product.per100!.carbsG, 57.5);
    expect(product.per100!.fatG, 30.9);
    expect(product.perServing!.kcal, 162);
    expect(product.perServing!.proteinG, 1.9);
    expect(product.perServing!.carbsG, isNull);
  });

  test('uses kJ when kcal is absent', () {
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': 'Plain',
        'nutriments': <String, Object?>{'energy-kj_100g': '1046'},
      }),
      code: '4006381333931',
    )!;
    expect(product.per100!.kcal, closeTo(250, 0.01));
  });

  test('missing values stay missing, out-of-range values are dropped', () {
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': 'Odd',
        'nutriments': <String, Object?>{
          'energy-kcal_100g': '1500',
          'proteins_100g': '150',
          'carbohydrates_100g': '-2',
          'fat_100g': '20',
          'energy-kcal_serving': '6000',
          'proteins_serving': '501',
          'fat_serving': '5',
        },
      }),
      code: '4006381333931',
    )!;
    expect(product.per100!.kcal, isNull);
    expect(product.per100!.proteinG, isNull);
    expect(product.per100!.carbsG, isNull);
    expect(product.per100!.fatG, 20);
    expect(product.perServing!.kcal, isNull);
    expect(product.perServing!.proteinG, isNull);
  });

  test('per-serving values work without any per-100 values', () {
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': 'Bar',
        'serving_quantity': '45',
        'serving_quantity_unit': 'g',
        'nutriments': <String, Object?>{
          'energy-kcal_serving': '210',
          'proteins_serving': '7',
        },
      }),
      code: '4006381333931',
    )!;
    expect(product.per100, isNull);
    expect(product.perServing!.kcal, 210);
    expect(product.isUsable, isTrue);
  });

  test('a serving in another unit than the pack is not converted', () {
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': 'Syrup',
        'product_quantity': 500,
        'product_quantity_unit': 'ml',
        'serving_quantity': 20,
        'serving_quantity_unit': 'g',
        'nutriments': <String, Object?>{'energy-kcal_100g': 300},
      }),
      code: '4006381333931',
    )!;
    expect(product.unit, 'ml');
    expect(product.packGrams, 500);
    expect(product.servingGrams, isNull);
  });

  test('a name is one line and at most 80 characters', () {
    final String long = List<String>.filled(100, 'a').join();
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': '$long\nsecond line',
        'nutriments': <String, Object?>{'energy-kcal_100g': '1'},
      }),
      code: '4006381333931',
    )!;
    expect(product.name.length, 80);
    expect(product.name.contains('\n'), isFalse);
  });

  test('a product without usable values is not usable', () {
    final FoodProduct product = parseOpenFoodFactsProduct(
      _product(<String, Object?>{
        'product_name': 'Empty',
        'nutriments': <String, Object?>{},
      }),
      code: '4006381333931',
    )!;
    expect(product.isUsable, isFalse);
  });

  test('stored products are checked again when read', () {
    final FoodProduct good = FoodProduct(
      code: '4006381333931',
      name: 'Good',
      unit: 'g',
      servingGrams: 30,
      per100: const Nutriments(kcal: 100, proteinG: 2),
      userTyped: true,
    );
    final FoodProduct? read = FoodProduct.fromStoredJson(good.toJson());
    expect(read, isNotNull);
    expect(read!.name, 'Good');
    expect(read.userTyped, isTrue);
    expect(read.per100!.kcal, 100);

    final Map<String, Object?> broken = Map<String, Object?>.of(good.toJson())
      ..['per100'] = <String, Object?>{'kcal': 5000, 'proteinG': 500};
    expect(FoodProduct.fromStoredJson(broken), isNull);
  });
}
