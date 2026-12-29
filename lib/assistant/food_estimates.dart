/// Repairs the meals and spending an AI service returned before they are
/// saved: a food with no real calories gets an estimate or is asked about,
/// never saved as a silent 0, and a purchase carries the name of the food it
/// was logged with.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/local/src/food_parser.dart' show estimateByName;

/// Names that can truly have no calories. Only these may be saved as 0.
final RegExp _calorieFree = RegExp(
  r'\b(?:water|paani|pani|diet|zero|sugar[- ]?free|unsweetened|tea|coffee|'
  r'espresso|americano|gum|ice(?!\s+cream)|vitamins?|tablets?|pills?|'
  r'supplements?|creatine|electrolytes?)\b',
  caseSensitive: false,
);

/// Tea and coffee with these are not calorie-free.
final RegExp _sweetOrMilky = RegExp(
  r'\b(?:milk|masala|sweet|honey|cream|with\s+sugar)\b',
  caseSensitive: false,
);

/// "0 kcal", "no calories": the user gave the zero.
final RegExp _saidZero = RegExp(
  r'\b(?:0|zero|no)\s*(?:k?cals?|(?:k?)calories?)\b',
  caseSensitive: false,
);

/// "idk the amount", "not sure about the nutrition".
final RegExp _unsure = RegExp(
  r"\b(?:idk|dunno|no\s+idea|not\s+(?:really\s+)?sure|unsure|"
  r"(?:do\s+not|don'?t|dont)\s+(?:really\s+)?know|estimate|guess|"
  r"roughly|approx(?:imately)?)\b",
  caseSensitive: false,
);

/// [result] ready to save, given the user's own words in [text].
LocalAgentResult repairFood(LocalAgentResult result, String text) {
  if (result is AddMeal) return _repairMeal(result, text);
  if (result is! Several) return result;
  final List<LocalAgentResult> repaired = <LocalAgentResult>[
    for (final LocalAgentResult r in result.results)
      r is AddMeal ? _repairMeal(r, text) : r,
  ];
  final List<AddMeal> meals = repaired.whereType<AddMeal>().toList();
  final int purchases = repaired.whereType<AddSpending>().length;
  // With several meals or purchases it is not known which belongs to which.
  if (meals.length != 1 || purchases != 1) {
    return Several(results: repaired, spans: result.spans);
  }
  final String names = meals.single.items
      .map((MealItem i) => i.name)
      .join(', ');
  return Several(
    results: <LocalAgentResult>[
      for (final LocalAgentResult r in repaired)
        r is AddSpending && r.note.trim().isEmpty
            ? AddSpending(
                amountMinorUnits: r.amountMinorUnits,
                category: r.category,
                note: names,
                day: r.day,
                currency: r.currency,
                spans: r.spans,
              )
            : r,
    ],
    spans: result.spans,
  );
}

AddMeal _repairMeal(AddMeal meal, String text) => AddMeal(
  items: <MealItem>[
    for (final MealItem item in meal.items) _repairItem(item, text),
  ],
  mealType: meal.mealType,
  spans: meal.spans,
);

MealItem _repairItem(MealItem item, String text) {
  final double? kcal = item.kcal;
  if (kcal != null && kcal > 0) {
    // A number the user said is theirs, however unsure they sounded.
    final bool said = RegExp('\\b${kcal.round()}\\b').hasMatch(text);
    final bool estimated = !said && (item.estimated || _unsure.hasMatch(text));
    return _withValues(item, estimated: estimated);
  }
  if (kcal != null && _saidZero.hasMatch(text)) return item;
  final double fromMacros =
      4 * (item.protein ?? 0) + 4 * (item.carbs ?? 0) + 9 * (item.fat ?? 0);
  if (fromMacros >= 1) {
    return _withValues(item, kcal: fromMacros, estimated: true);
  }
  final bool free =
      kcal != null &&
      _calorieFree.hasMatch(item.name) &&
      !_sweetOrMilky.hasMatch(item.name);
  final MealItem? known = estimateByName(
    item.name,
    item.quantity,
    exactOnly: free,
  );
  if (known == null && free) return item;
  return known ?? MealItem(name: item.name, quantity: item.quantity);
}

MealItem _withValues(MealItem i, {double? kcal, required bool estimated}) =>
    MealItem(
      name: i.name,
      quantity: i.quantity,
      kcal: kcal ?? i.kcal,
      protein: i.protein,
      carbs: i.carbs,
      fat: i.fat,
      estimated: estimated,
    );
