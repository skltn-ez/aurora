/// Products already looked up while this app stayed open, so scanning the
/// same pack twice does not ask the database twice. Not written anywhere.
library;

import 'product.dart';

final class BarcodeMemory {
  final Map<String, FoodProduct?> _seen = <String, FoodProduct?>{};

  /// Whether this code was looked up since the app opened.
  bool contains(String code) => _seen.containsKey(code);

  /// The remembered product, or null when the code was remembered as unknown.
  FoodProduct? product(String code) => _seen[code];

  bool wasNotFound(String code) =>
      _seen.containsKey(code) && _seen[code] == null;

  void rememberProduct(FoodProduct product) => _seen[product.code] = product;

  void rememberNotFound(String code) => _seen[code] = null;
}
