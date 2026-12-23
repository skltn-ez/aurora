/// Products the user typed in for codes the database does not know. They live
/// in the existing settings table under one key, never leave the phone, and
/// are checked again every time they are read.
library;

import 'dart:convert';

import '../../../data/data.dart';
import 'gtin.dart';
import 'product.dart';

/// The settings key that holds the JSON list.
const String knownFoodProductsKey = SettingKeys.knownFoodProducts;

/// How many typed products are kept, newest first.
const int knownFoodProductsMax = 200;

final class KnownFoodProducts {
  KnownFoodProducts(this.settings);

  final SettingsRepository settings;

  /// Every remembered product, newest first. A damaged value is empty.
  Future<List<FoodProduct>> load() async {
    final String? raw;
    try {
      raw = await settings.getString(knownFoodProductsKey);
    } catch (_) {
      return const <FoodProduct>[];
    }
    if (raw == null || raw.trim().isEmpty) return const <FoodProduct>[];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const <FoodProduct>[];
    }
    if (decoded is! List) return const <FoodProduct>[];
    final List<FoodProduct> out = <FoodProduct>[];
    for (final Object? item in decoded) {
      final FoodProduct? product = FoodProduct.fromStoredJson(item);
      if (product == null) continue;
      // The code is checked again too: a bad digit is not a product.
      if (validateBarcodeDigits(product.code) != null) out.add(product);
      if (out.length >= knownFoodProductsMax) break;
    }
    return out;
  }

  /// The typed product for [code], when there is one. It wins over a lookup.
  Future<FoodProduct?> find(String code) async {
    for (final FoodProduct product in await load()) {
      if (product.code == code) return product;
    }
    return null;
  }

  /// Stores [product] as the newest entry, replacing an older one with the
  /// same code and dropping the oldest beyond [knownFoodProductsMax].
  Future<void> save(FoodProduct product) async {
    final List<FoodProduct> all = await load();
    final List<FoodProduct> next = <FoodProduct>[
      product.copyWith(userTyped: true),
      for (final FoodProduct other in all)
        if (other.code != product.code) other,
    ];
    if (next.length > knownFoodProductsMax) {
      next.removeRange(knownFoodProductsMax, next.length);
    }
    await settings.setString(
      knownFoodProductsKey,
      jsonEncode(<Map<String, Object?>>[
        for (final FoodProduct item in next) item.toJson(),
      ]),
    );
  }
}
