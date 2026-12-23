/// Portion choices for a scanned product and the nutrition for the chosen
/// amount. Never converts between weight and servings without a known weight.
library;

import '../../../platform/barcode/barcode.dart';

/// The kinds of portion the result sheet offers.
enum BarcodeChoiceKind { serving, hundred, wholePack, own }

/// One portion choice. [grams] is in the product's g or ml unit; [servings]
/// counts servings when the product lists only per-serving values.
final class BarcodeChoice {
  const BarcodeChoice({
    required this.kind,
    required this.label,
    required this.itemText,
    this.grams,
    this.servings,
  });

  final BarcodeChoiceKind kind;
  final String label;

  /// The amount as it goes into the meal item's name.
  final String itemText;
  final double? grams;
  final double? servings;
}

/// The choices for one product, and how a typed own amount is read.
final class BarcodeAmounts {
  const BarcodeAmounts({
    required this.choices,
    required this.gramsBased,
    required this.unit,
  });

  final List<BarcodeChoice> choices;

  /// True when the own amount field is in g/ml, false when it is servings.
  final bool gramsBased;
  final String unit;

  String get ownFieldLabel =>
      gramsBased ? 'Your own amount ($unit)' : 'Your own amount (servings)';

  /// `150 g` or `2 servings`, for the item name.
  String ownItemText(double value) {
    if (gramsBased) return '${formatProductNumber(value)} $unit';
    return value == 1 ? '1 serving' : '${formatProductNumber(value)} servings';
  }

  /// The nutrition for [choice]; missing values stay missing.
  Nutriments nutrientsOf(
    FoodProduct product,
    BarcodeChoice choice, {
    double? own,
  }) {
    final Nutriments? per100 = product.per100;
    final Nutriments? perServing = product.perServing;
    final double? serving = product.servingGrams;
    final double? pack = product.packGrams;
    switch (choice.kind) {
      case BarcodeChoiceKind.serving:
        // The pack's own serving values first, gaps filled from per 100.
        final Nutriments worked = per100 != null && serving != null
            ? per100.scaled(serving / 100)
            : Nutriments.empty;
        return Nutriments(
          kcal: perServing?.kcal ?? worked.kcal,
          proteinG: perServing?.proteinG ?? worked.proteinG,
          carbsG: perServing?.carbsG ?? worked.carbsG,
          fatG: perServing?.fatG ?? worked.fatG,
        );
      case BarcodeChoiceKind.hundred:
        return per100 ?? Nutriments.empty;
      case BarcodeChoiceKind.wholePack:
        if (per100 != null && pack != null) {
          return per100.scaled(pack / 100);
        }
        if (perServing != null &&
            serving != null &&
            serving > 0 &&
            pack != null) {
          return perServing.scaled(pack / serving);
        }
        return Nutriments.empty;
      case BarcodeChoiceKind.own:
        if (own == null || own <= 0) return Nutriments.empty;
        if (gramsBased) {
          return per100 == null ? Nutriments.empty : per100.scaled(own / 100);
        }
        if (perServing != null && perServing.hasAny) {
          return perServing.scaled(own);
        }
        if (per100 != null && serving != null) {
          return per100.scaled(serving * own / 100);
        }
        return Nutriments.empty;
    }
  }
}

/// Builds the portions this product supports.
BarcodeAmounts amountsFor(FoodProduct product) {
  final String unit = product.unitOfServing;
  final Nutriments? per100 = product.per100;
  final Nutriments? perServing = product.perServing;
  final double? serving = product.servingGrams;
  final double? pack = product.packGrams;
  final bool gramsBased = per100?.hasAny ?? false;
  final List<BarcodeChoice> choices = <BarcodeChoice>[];

  final bool servingPossible =
      (perServing?.hasAny ?? false) ||
      (gramsBased && serving != null && serving > 0);
  if (servingPossible) {
    final bool withWeight = serving != null && serving > 0;
    choices.add(
      BarcodeChoice(
        kind: BarcodeChoiceKind.serving,
        label: withWeight
            ? '1 serving (${formatProductNumber(serving)} $unit)'
            : '1 serving',
        itemText: withWeight
            ? '${formatProductNumber(serving)} $unit'
            : '1 serving',
        grams: withWeight ? serving : null,
        servings: 1,
      ),
    );
  }
  if (gramsBased) {
    choices.add(
      BarcodeChoice(
        kind: BarcodeChoiceKind.hundred,
        label: '100 $unit',
        itemText: '100 $unit',
        grams: 100,
      ),
    );
  }
  final bool packByWeight = gramsBased && pack != null && pack > 0;
  final bool packByServings =
      !gramsBased &&
      (perServing?.hasAny ?? false) &&
      serving != null &&
      serving > 0 &&
      pack != null &&
      pack > 0;
  if (packByWeight || packByServings) {
    choices.add(
      BarcodeChoice(
        kind: BarcodeChoiceKind.wholePack,
        label: 'Whole pack',
        itemText: packByWeight
            ? 'whole pack (${formatProductNumber(pack)} $unit)'
            : 'whole pack (${formatProductNumber(pack / serving!)} servings)',
        grams: packByWeight ? pack : null,
        servings: packByServings ? pack / serving : null,
      ),
    );
  }
  return BarcodeAmounts(choices: choices, gramsBased: gramsBased, unit: unit);
}

/// The meal note for values the pack does not list, such as
/// `Protein not listed`.
String missingNutritionNote(Nutriments nutrients) {
  final List<String> missing = <String>[
    if (nutrients.proteinG == null) 'Protein not listed',
    if (nutrients.carbsG == null) 'Carbs not listed',
    if (nutrients.fatG == null) 'Fat not listed',
  ];
  return missing.join(', ');
}
