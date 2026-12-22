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
