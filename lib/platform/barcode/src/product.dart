/// A packaged food as Aurora knows it: its name, pack and serving sizes, and
/// nutrition per 100 g/ml and per serving. Open Food Facts data is volunteer
/// data, so every number is checked here before a screen sees it.
library;

/// Energy and macros for one base: per 100 g/ml or per serving. A null value
/// means the pack does not list it, never zero.
final class Nutriments {
  const Nutriments({this.kcal, this.proteinG, this.carbsG, this.fatG});

  final double? kcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;

  static const Nutriments empty = Nutriments();

  bool get hasAny =>
      kcal != null || proteinG != null || carbsG != null || fatG != null;

  bool get isEmpty => !hasAny;

  /// The same values for a portion of this base. Missing values stay missing.
  Nutriments scaled(double factor) => Nutriments(
    kcal: _scaled(kcal, factor),
    proteinG: _scaled(proteinG, factor),
    carbsG: _scaled(carbsG, factor),
    fatG: _scaled(fatG, factor),
  );

  static double? _scaled(double? value, double factor) =>
      value == null ? null : value * factor;

  Map<String, Object?> toJson() => <String, Object?>{
    'kcal': kcal,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
  };

  /// Reads a stored object, checking every value again.
  static Nutriments? fromJson(Object? value, {required bool perServing}) {
    if (value is! Map) return null;
    final double kcalLimit = perServing ? 5000 : 1000;
    final double gramLimit = perServing ? 500 : 100;
    final Nutriments read = Nutriments(
      kcal: _range(_number(value['kcal']), 0, kcalLimit),
      proteinG: _range(_number(value['proteinG']), 0, gramLimit),
      carbsG: _range(_number(value['carbsG']), 0, gramLimit),
      fatG: _range(_number(value['fatG']), 0, gramLimit),
    );
    return read.hasAny ? read : null;
  }

  /// Reads the OFF `nutriments` object for one base.
  ///
  /// Energy comes from `energy-kcal_<base>`, or from `energy-kj_<base>` when
  /// no kcal is given. Values outside the allowed ranges are treated as
  /// missing.
  static Nutriments fromOpenFoodFacts(
    Object? value, {
    required bool perServing,
  }) {
    if (value is! Map) return Nutriments.empty;
    final String base = perServing ? 'serving' : '100g';
    final double kcalLimit = perServing ? 5000 : 1000;
    final double gramLimit = perServing ? 500 : 100;
    return Nutriments(
      kcal: _kcal(value, base, kcalLimit),
      proteinG: _range(_number(value['proteins_$base']), 0, gramLimit),
      carbsG: _range(_number(value['carbohydrates_$base']), 0, gramLimit),
      fatG: _range(_number(value['fat_$base']), 0, gramLimit),
    );
  }

  static double? _kcal(Map<Object?, Object?> value, String base, double limit) {
    final double? kcal = _range(_number(value['energy-kcal_$base']), 0, limit);
    if (kcal != null) return kcal;
    final double? kj = _number(value['energy-kj_$base']);
    if (kj == null || !kj.isFinite || kj < 0) return null;
    return _range(kj / 4.184, 0, limit);
  }
}

/// One food product. [unit] is 'g' or 'ml'; it labels portions without
/// changing any number.
final class FoodProduct {
  const FoodProduct({
    required this.code,
    required this.name,
    this.brand = '',
    this.packSize = '',
    this.packGrams,
    this.unit = 'g',
    this.servingGrams,
    this.per100,
    this.perServing,
    this.userTyped = false,
  });

  /// The digits read from the barcode, check digit included.
  final String code;
  final String name;
  final String brand;

  /// The pack's printed size, such as `400 g`.
  final String packSize;

  /// The pack's weight in g/ml, when the lookup gives one.
  final double? packGrams;
  final String unit;

  /// One serving's weight in g/ml, when known.
  final double? servingGrams;

  final Nutriments? per100;
  final Nutriments? perServing;

  /// True for a product the user typed in themselves.
  final bool userTyped;

  /// A product with a name and at least one nutrition value is usable. One
  /// with nothing usable is shown as unknown, like a failed lookup.
  bool get isUsable =>
      name.isNotEmpty &&
      ((per100?.hasAny ?? false) || (perServing?.hasAny ?? false));

  String get unitOfServing => unit == 'ml' ? 'ml' : 'g';

  FoodProduct copyWith({
    String? name,
    String? brand,
    String? packSize,
    double? packGrams,
    String? unit,
    double? servingGrams,
    Nutriments? per100,
    Nutriments? perServing,
    bool? userTyped,
  }) => FoodProduct(
    code: code,
    name: name ?? this.name,
    brand: brand ?? this.brand,
    packSize: packSize ?? this.packSize,
    packGrams: packGrams ?? this.packGrams,
    unit: unit ?? this.unit,
    servingGrams: servingGrams ?? this.servingGrams,
    per100: per100 ?? this.per100,
    perServing: perServing ?? this.perServing,
    userTyped: userTyped ?? this.userTyped,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'code': code,
    'name': name,
    'brand': brand,
    'packSize': packSize,
    'packGrams': packGrams,
    'unit': unitOfServing,
    'servingGrams': servingGrams,
    'per100': per100?.toJson(),
    'perServing': perServing?.toJson(),
  };

  /// Reads one remembered product, checking all of it again. Null means the
  /// saved value is damaged and must be dropped.
  static FoodProduct? fromStoredJson(Object? value) {
    if (value is! Map) return null;
    final String? code = _cleanText(value['code'], max: 14);
    if (code == null || !RegExp(r'^[0-9]{8,14}$').hasMatch(code)) {
      return null;
    }
    final String? name = _cleanText(value['name']);
    if (name == null || name.isEmpty) return null;
    final Nutriments? per100 = Nutriments.fromJson(
      value['per100'],
      perServing: false,
    );
    final Nutriments? perServing = Nutriments.fromJson(
      value['perServing'],
      perServing: true,
    );
    if (per100 == null && perServing == null) return null;
    final String unit = value['unit'] == 'ml' ? 'ml' : 'g';
    return FoodProduct(
      code: code,
      name: name,
      brand: _cleanText(value['brand']) ?? '',
      packSize: _cleanText(value['packSize']) ?? '',
      packGrams: _positive(value['packGrams']),
      unit: unit,
      servingGrams: _positive(value['servingGrams']),
      per100: per100,
      perServing: perServing,
      userTyped: true,
    );
  }
}

/// Reads the product part of an Open Food Facts reply. Returns null only when
/// there is no product object at all; callers check [FoodProduct.isUsable].
FoodProduct? parseOpenFoodFactsProduct(
  Map<String, Object?> json, {
  required String code,
}) {
  final Object? raw = json['product'];
  final Map<Object?, Object?>? product = raw is Map
      ? raw
      : (json.containsKey('product_name') ? json : null);
  if (product == null) return null;

  final String? name = _cleanText(product['product_name']);
  final String? brand = _cleanText(product['brands']);
  final String? quantity = _cleanText(product['quantity']);

  final double? packQuantity = _positive(product['product_quantity']);
  String? packUnit = _unit(product['product_quantity_unit']);
  final double? packGrams = packUnit == null ? null : packQuantity;

  double? servingGrams = _positive(product['serving_quantity']);
  String? servingUnit = _unit(product['serving_quantity_unit']);
  final _ServingText? fromSize = _servingFromText(product['serving_size']);
  if (servingGrams == null && fromSize != null) {
    servingGrams = fromSize.grams;
    servingUnit ??= fromSize.unit;
  }

  final String unit = packUnit ?? servingUnit ?? 'g';
  // A drink's pack in ml with a serving in g (or the other way round) cannot
  // share one unit, and guessing a density would be wrong.
  if (servingUnit != null && servingUnit != unit) servingGrams = null;
  final String packSize = (quantity != null && quantity.isNotEmpty)
      ? quantity
      : (packGrams != null
            ? '${formatProductNumber(packGrams)} ${packUnit!}'
            : '');

  final Nutriments per100 = Nutriments.fromOpenFoodFacts(
    product['nutriments'],
    perServing: false,
  );
  final Nutriments perServing = Nutriments.fromOpenFoodFacts(
    product['nutriments'],
    perServing: true,
  );

  return FoodProduct(
    code: code,
    name: name ?? '',
    brand: brand ?? '',
    packSize: packSize,
    packGrams: packGrams,
    unit: unit,
    servingGrams: servingGrams,
    per100: per100.isEmpty ? null : per100,
    perServing: perServing.isEmpty ? null : perServing,
  );
}

/// `400`, `30.5`: a measurement without trailing zeroes.
String formatProductNumber(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  final String text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// A trimmed single line, at most [max] characters. Non-text values and empty
/// text give null.
String? _cleanText(Object? value, {int max = 80}) {
  final String? text = switch (value) {
    String s => s,
    num n => n.toString(),
    _ => null,
  };
  if (text == null) return null;
  final String line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (line.isEmpty) return null;
  final List<int> runes = line.runes.toList();
  if (runes.length <= max) return line;
  return String.fromCharCodes(runes.take(max)).trim();
}

double? _number(Object? value) {
  final double? parsed = switch (value) {
    num n => n.toDouble(),
    String s => double.tryParse(s.trim().replaceAll(',', '.')),
    _ => null,
  };
  if (parsed == null || !parsed.isFinite) return null;
  return parsed;
}

double? _range(double? value, double min, double max) {
  if (value == null || !value.isFinite) return null;
  if (value < min || value > max) return null;
  return value;
}

double? _positive(Object? value) {
  final double? parsed = _number(value);
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}

String? _unit(Object? value) {
  final String? text = _cleanText(value, max: 4)?.toLowerCase();
  return text == 'g' || text == 'ml' ? text : null;
}

final RegExp _servingSize = RegExp(
  r'^([0-9]+(?:[.,][0-9]+)?)\s*(g|ml)\b',
  caseSensitive: false,
);

final class _ServingText {
  const _ServingText(this.grams, this.unit);

  final double grams;
  final String unit;
}

/// Reads `30 g` or `30 ml` from the free-text serving size.
_ServingText? _servingFromText(Object? value) {
  if (value is! String) return null;
  final Match? match = _servingSize.firstMatch(
    value.replaceAll(RegExp(r'\s+'), ' ').trim(),
  );
  if (match == null) return null;
  final double? grams = double.tryParse(match.group(1)!.replaceAll(',', '.'));
  if (grams == null || grams <= 0) return null;
  return _ServingText(grams, match.group(2)!.toLowerCase());
}
