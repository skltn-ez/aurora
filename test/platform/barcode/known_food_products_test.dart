import 'dart:convert';

import 'package:aurora/platform/barcode/barcode.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';

String _code(int n) {
  final String base = '400000${n.toString().padLeft(6, '0')}';
  var sum = 0;
  for (var i = 0; i < base.length; i++) {
    final int digit = int.parse(base[i]);
    sum += digit * ((base.length - i).isOdd ? 3 : 1);
  }
  return '$base${(10 - sum % 10) % 10}';
}

FoodProduct _typed(String code, String name, {double kcal = 100}) =>
    FoodProduct(
      code: code,
      name: name,
      unit: 'g',
      per100: Nutriments(kcal: kcal, proteinG: 1),
      userTyped: true,
    );

void main() {
  test('saves newest first and replaces the same code', () async {
    final Env env = Env();
    addTearDown(env.close);
    final KnownFoodProducts store = KnownFoodProducts(env.settings);

    await store.save(_typed(_code(1), 'First'));
    await store.save(_typed(_code(2), 'Second'));
    List<FoodProduct> all = await store.load();
    expect(all.map((FoodProduct p) => p.name), <String>['Second', 'First']);

    await store.save(_typed(_code(1), 'First changed'));
    all = await store.load();
    expect(all.map((FoodProduct p) => p.name), <String>[
      'First changed',
      'Second',
    ]);
    expect(all.length, 2);
  });

  test('a typed product is found by its code', () async {
    final Env env = Env();
    addTearDown(env.close);
    final KnownFoodProducts store = KnownFoodProducts(env.settings);
    await store.save(_typed(_code(5), 'Found'));

    final FoodProduct? product = await store.find(_code(5));
    expect(product, isNotNull);
    expect(product!.name, 'Found');
    expect(product.userTyped, isTrue);
    expect(await store.find(_code(6)), isNull);
  });

  test('a damaged value reads as empty', () async {
    final Env env = Env();
    addTearDown(env.close);
    final KnownFoodProducts store = KnownFoodProducts(env.settings);

    await env.settings.setString(knownFoodProductsKey, '{not json');
    expect(await store.load(), isEmpty);

    await env.settings.setString(knownFoodProductsKey, '{"a":1}');
    expect(await store.load(), isEmpty);
  });

  test('damaged entries are dropped and good ones kept', () async {
    final Env env = Env();
    addTearDown(env.close);
    final KnownFoodProducts store = KnownFoodProducts(env.settings);
    final Map<String, Object?> good = _typed(_code(7), 'Good').toJson();
    final Map<String, Object?> bad = _typed(_code(8), 'Bad').toJson()
      ..['per100'] = <String, Object?>{'kcal': 9000, 'proteinG': 900};
    final Map<String, Object?> badCode = _typed(_code(9), 'Bad code').toJson()
      ..['code'] = '4006381333932';

    await env.settings.setString(
      knownFoodProductsKey,
      jsonEncode(<Object?>[good, bad, badCode, 'not an object']),
    );
    final List<FoodProduct> all = await store.load();
    expect(all.length, 1);
    expect(all.single.name, 'Good');
  });

  test('keeps the newest 200', () async {
    final Env env = Env();
    addTearDown(env.close);
    final KnownFoodProducts store = KnownFoodProducts(env.settings);
    final List<Map<String, Object?>> old = <Map<String, Object?>>[
      for (var i = 0; i < 205; i++) _typed(_code(i), 'Old $i').toJson(),
    ];
    await env.settings.setString(knownFoodProductsKey, jsonEncode(old));

    await store.save(_typed(_code(999), 'Newest'));
    final List<FoodProduct> all = await store.load();
    expect(all.length, knownFoodProductsMax);
    expect(all.first.name, 'Newest');
  });
}
