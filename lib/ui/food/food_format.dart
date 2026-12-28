/// Food text: calories and grams are rounded like the design's `fmt`, and
/// servings read as `1`, `1.5` or `0.5`.
library;

/// `1,240` for a calorie or gram number (rounded, grouped).
String formatKcal(num value) {
  final String digits = value.round().abs().toString();
  final String grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match m) => ',',
  );
  return value.round() < 0 ? '-$grouped' : grouped;
}

/// `1`, `1.5`, `0.5` — servings never show more than one decimal.
String formatServings(double servings) {
  final double rounded = (servings * 2).round() / 2;
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toStringAsFixed(1);
}

/// The meal a new food is counted as for [now], by time of day: breakfast in
/// the morning, lunch at midday, dinner in the evening, a snack otherwise.
/// The barcode result sheet and "Add food yourself" both start from it.
String mealKindForTime(DateTime now) {
  final int minutes = now.hour * 60 + now.minute;
  if (minutes >= 4 * 60 && minutes < 11 * 60) return 'Breakfast';
  if (minutes >= 11 * 60 && minutes < 16 * 60) return 'Lunch';
  if (minutes >= 16 * 60 && minutes < 21 * 60) return 'Dinner';
  return 'Snack';
}
