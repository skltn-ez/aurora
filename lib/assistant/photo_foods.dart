/// The foods a photo turned up: each different food once, and a short title.
///
/// Pure Dart, so the rules can be tested without a widget, a database or a
/// network. Money and nutrition arithmetic stay on the rows; this file only
/// folds and names them.
library;

import 'package:aurora/agent/local/local_agent.dart';

/// The foods in [items], each different food once.
///
/// Two items are the same when the name (trimmed, any case) and quantity,
/// kcal, protein, carbs and fat are all equal. If the whole list is one block
/// of two or more different foods repeated (A B A B, A B C A B C), the first
/// block stands. Otherwise equal items become one row where the first stood,
/// with quantity, kcal and nutrients added together; an unknown value stays
/// unknown. The same name with different numbers stays as separate rows.
List<MealItem> eachFoodOnce(List<MealItem> items) {
  if (items.isEmpty) {
    return const <MealItem>[];
  }
  final int? period = _period(items);
  if (period != null) {
    return items.sublist(0, period);
  }
  final List<MealItem> kept = <MealItem>[];
  for (final MealItem item in items) {
    final int at = kept.indexWhere((MealItem row) => _same(row, item));
    if (at < 0) {
      kept.add(item);
    } else {
      kept[at] = _joined(kept[at], item);
    }
  }
  return kept;
}

/// A short title for a meal of [names]: the text before the first `,`, `(`,
/// `/` or `;` if that is not empty, else the whole name. Repeats (any case)
/// are left out. One name: A. Two: A and B. More: A, B and 2 more.
String mealTitle(List<String> names) {
  final List<String> short = <String>[];
  for (final String name in names) {
    final String cut = _short(name);
    if (cut.isEmpty) continue;
    final String lower = cut.toLowerCase();
    if (short.any((String seen) => seen.toLowerCase() == lower)) continue;
    short.add(cut);
  }
  if (short.isEmpty) {
    return '';
  }
  final String first = _upperFirst(short.first);
  if (short.length == 1) {
    return first;
  }
  if (short.length == 2) {
    return '$first and ${short[1]}';
  }
  return '$first, ${short[1]} and ${short.length - 2} more';
}

/// The shortest block of two or more different foods that the whole list
/// repeats, or null when the list is not whole repeated blocks. A block with an
/// equal pair inside it is not a block of different foods.
int? _period(List<MealItem> items) {
  final int n = items.length;
  for (int p = 2; p <= n ~/ 2; p++) {
    if (n % p != 0) continue;
    bool repeats = true;
    for (int i = p; i < n && repeats; i++) {
      repeats = _same(items[i], items[i % p]);
    }
    if (!repeats) continue;
    bool distinct = true;
    for (int i = 0; i < p && distinct; i++) {
      for (int j = i + 1; j < p && distinct; j++) {
        distinct = !_same(items[i], items[j]);
      }
    }
    if (distinct) return p;
  }
  return null;
}

bool _same(MealItem a, MealItem b) =>
    a.name.trim().toLowerCase() == b.name.trim().toLowerCase() &&
    a.quantity == b.quantity &&
    a.kcal == b.kcal &&
    a.protein == b.protein &&
    a.carbs == b.carbs &&
    a.fat == b.fat;

MealItem _joined(MealItem a, MealItem b) => MealItem(
  name: a.name,
  quantity: a.quantity + b.quantity,
  kcal: _added(a.kcal, b.kcal),
  protein: _added(a.protein, b.protein),
  carbs: _added(a.carbs, b.carbs),
  fat: _added(a.fat, b.fat),
);

/// An unknown value stays unknown.
double? _added(double? a, double? b) => a == null || b == null ? null : a + b;

String _short(String name) {
  int end = name.length;
  for (final String mark in const <String>[',', '(', '/', ';']) {
    final int at = name.indexOf(mark);
    if (at >= 0 && at < end) end = at;
  }
  final String cut = name.substring(0, end).trim();
  return cut.isEmpty ? name.trim() : cut;
}

String _upperFirst(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}
