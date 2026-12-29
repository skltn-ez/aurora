/// Internal meal and food parsing for the local agent.
library;

import 'day_parser.dart' show dateOnly;
import 'food_index.dart';
import 'habit_parser.dart';
import 'models.dart';
import 'money_parser.dart' show saidPrice;
import 'text_utils.dart';
import 'time_parser.dart';

/// A meal was said but no food is known ("dinner khaye"): ask, never guess.
const MealParseOutcome _unknownMeal = MealParseOutcome(
  matched: true,
  result: NotUnderstood(
    suggestion: 'What did you eat? Try "I had dal bhat for lunch".',
  ),
);

class MealParseOutcome {
  const MealParseOutcome({required this.matched, this.result});

  final bool matched;
  final LocalAgentResult? result;
}

class _QuantityResult {
  const _QuantityResult(this.quantity, this.remainder, {this.measured = false});

  final double quantity;
  final String remainder;

  /// True when the amount was a weight or volume ("200 g", "1 l"), which
  /// cannot be turned into servings, so nutrition stays unknown.
  final bool measured;
}

const Map<String, double> _numberWords = <String, double>{
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'half': 0.5,
  'quarter': 0.25,
};

final RegExp _quantityPattern = RegExp(
  r'^(\d+\s+\d+/\d+|\d+/\d+|'
  r'\d+(?:\.\d+)?\s*(?:g|kg|ml|l|grams?|kgs?|millilit(?:er|re)s?|'
  r'lit(?:er|re)s?)\b|'
  r'\d+(?:\.\d+)?|[a-z]+)\b\.?\s*',
  caseSensitive: false,
);

final RegExp _measureUnitPattern = RegExp(
  r'(?:millilit(?:er|re)s?|lit(?:er|re)s?|grams?|kgs?|kg|ml|g|l)$',
  caseSensitive: false,
);

final RegExp _measurePattern = RegExp(
  r'^(?:(?:glasses?|cups?|bowls?|plates?|pieces?|slices?|servings?|'
  r'portions?|cans?|bottles?|tablespoons?|tbsp|teaspoons?|tsp|grams?|g|kg|'
  r'ml|l)\s+of\s+|(?:glasses?|cups?|bowls?|plates?|pieces?|slices?|'
  r'servings?|portions?|cans?|bottles?)\s+)',
  caseSensitive: false,
);

_QuantityResult _parseQuantity(String raw) {
  final String text = raw.trim();
  final RegExpMatch? match = _quantityPattern.firstMatch(text);
  if (match == null) {
    return _QuantityResult(1, text);
  }
  final String token = match.group(1)!.toLowerCase();
  // Only a token with digits can be a measurement; otherwise words like
  // "dal" or "egg" would look like units ("l", "g").
  final bool measured =
      token.contains(RegExp(r'\d')) && _measureUnitPattern.hasMatch(token);
  double? quantity;
  if (token.contains(' ') && token.contains('/')) {
    final List<String> parts = token.split(' ');
    final double? whole = double.tryParse(parts[0]);
    final double? fraction = _parseFraction(parts[1]);
    if (whole != null && fraction != null) {
      quantity = whole + fraction;
    }
  } else if (token.contains('/')) {
    quantity = _parseFraction(token);
  } else {
    quantity = double.tryParse(token) ?? _numberWords[token];
  }
  if (quantity == null && measured) {
    // "200 g" style tokens: keep the number, flag it as a measure.
    final String number = token.replaceAll(_measureUnitPattern, '').trim();
    quantity = double.tryParse(number) ?? _parseFraction(number) ?? 1;
  }
  if (quantity == null) {
    return _QuantityResult(1, text);
  }
  String remainder = text.substring(match.end).trimLeft();
  remainder = remainder.replaceFirst(
    RegExp(r'^(?:a|an)\s+', caseSensitive: false),
    '',
  );
  remainder = remainder.replaceFirst(_measurePattern, '').trimLeft();
  remainder = remainder.replaceFirst(
    RegExp(r'^of\s+', caseSensitive: false),
    '',
  );
  return _QuantityResult(quantity, remainder, measured: measured);
}

double? _parseFraction(String token) {
  final List<String> parts = token.split('/');
  if (parts.length != 2) {
    return null;
  }
  final double? numerator = double.tryParse(parts[0]);
  final double? denominator = double.tryParse(parts[1]);
  if (numerator == null || denominator == null || denominator == 0) {
    return null;
  }
  return numerator / denominator;
}

String _cleanChunk(String value) {
  return value
      .trim()
      .replaceAll(RegExp(r'^[,;:\-\s]+'), '')
      .replaceAll(RegExp(r'[.!?,;:\-\s]+$'), '')
      .trim();
}

List<String> _splitFoodPhrase(String phrase, FoodIndex index) {
  final String cleaned = _cleanChunk(phrase);
  if (cleaned.isEmpty) {
    return <String>[];
  }

  final _QuantityResult whole = _parseQuantity(cleaned);
  if (index.lookup(whole.remainder) != null) {
    return <String>[cleaned];
  }

  final RegExp separator = RegExp(
    r'\s*(,|;|\band\b|\bwith\b|\bplus\b|&)\s*',
    caseSensitive: false,
  );
  final List<RegExpMatch> matches = separator.allMatches(cleaned).toList();
  if (matches.isEmpty) {
    return <String>[cleaned];
  }

  final List<String> parts = <String>[];
  final List<String> separators = <String>[];
  int cursor = 0;
  for (final RegExpMatch match in matches) {
    final String part = cleaned.substring(cursor, match.start).trim();
    final String sep = match.group(1)!.toLowerCase();
    if (part.isNotEmpty) {
      parts.add(part);
      separators.add(sep);
    }
    cursor = match.end;
  }
  final String tail = cleaned.substring(cursor).trim();
  if (tail.isNotEmpty) {
    parts.add(tail);
  }
  if (parts.isEmpty) {
    return <String>[];
  }
  if (parts.length == 1) {
    return parts;
  }

  String joinParts(int from, int to) {
    final StringBuffer buffer = StringBuffer(parts[from]);
    for (int k = from; k < to && k < separators.length; k++) {
      final String sep = separators[k];
      if (sep == 'and' || sep == 'with' || sep == 'plus') {
        buffer.write(' $sep ');
      } else if (sep == ',') {
        buffer.write(', ');
      } else {
        buffer.write(' & ');
      }
      buffer.write(parts[k + 1]);
    }
    return buffer.toString();
  }

  final List<String> chunks = <String>[];
  int i = 0;
  while (i < parts.length) {
    int best = i;
    for (int j = parts.length - 1; j > i; j--) {
      final String combined = joinParts(i, j);
      final _QuantityResult quantities = _parseQuantity(combined);
      if (index.lookup(quantities.remainder) != null) {
        best = j;
        break;
      }
    }
    chunks.add(joinParts(i, best));
    i = best + 1;
  }
  return chunks;
}

MealItem? _itemFromChunk(String raw, FoodIndex index) {
  final String cleaned = _cleanChunk(raw);
  if (cleaned.isEmpty) {
    return null;
  }
  _QuantityResult parsed = _parseQuantity(cleaned);
  // Phones write "two chapati" as "to chapati". Only before a known food.
  final RegExpMatch? heardTwo = RegExp(
    r'^too?\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (heardTwo != null && index.lookup(heardTwo.group(1)!) != null) {
    parsed = _QuantityResult(2, heardTwo.group(1)!);
  }
  // "2 momo plates" is two momo: the container word is not food.
  final String remainder = collapseWhitespace(parsed.remainder).replaceFirst(
    RegExp(
      r'\s+(?:plates?|pieces?|pcs|servings?|portions?|cans?|bottles?)$',
      caseSensitive: false,
    ),
    '',
  );
  if (remainder.isEmpty) {
    return null;
  }
  final FoodEntry? entry =
      index.lookup(remainder) ?? index.matchWithin(remainder);
  if (parsed.measured) {
    // A weight or volume cannot be converted to servings: keep the name but
    // never invent a calorie value.
    return MealItem(name: entry?.name ?? _cleanChunk(remainder), quantity: 1);
  }
  if (entry == null) {
    return MealItem(name: _cleanChunk(remainder), quantity: parsed.quantity);
  }
  final double q = parsed.quantity;
  return MealItem(
    name: entry.name,
    quantity: q,
    kcal: entry.kcal * q,
    protein: entry.protein * q,
    carbs: entry.carbs * q,
    fat: entry.fat * q,
  );
}

MealType mealTypeForHour(int hour) {
  if (hour >= 5 && hour < 11) {
    return MealType.breakfast;
  }
  if (hour >= 11 && hour < 16) {
    return MealType.lunch;
  }
  if (hour >= 16 && hour < 18) {
    return MealType.snack;
  }
  return MealType.dinner;
}

MealType? _explicitMealType(String text) {
  final RegExpMatch? match = RegExp(
    r'\b(breakfast|brunch|lunch|dinner|supper|snack)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) {
    return null;
  }
  return switch (match.group(1)!.toLowerCase()) {
    'breakfast' || 'brunch' => MealType.breakfast,
    'lunch' => MealType.lunch,
    'dinner' || 'supper' => MealType.dinner,
    _ => MealType.snack,
  };
}

MealParseOutcome parseMeal(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final String lower = text.toLowerCase();
  // "we should eat out sometime" is a plan, not a logged meal.
  if (RegExp(
    r'\b(?:should|could|would|might|may|will|want to|wanna|plan(?:ning)? to|'
    r"going to|gonna|let'?s|let us|every|daily|each)\b",
    caseSensitive: false,
  ).hasMatch(lower)) {
    return const MealParseOutcome(matched: false);
  }
  // "remind me in 20 mins to drink water" is a task, not a meal.
  if (RegExp(
    r"^\s*(?:(?:please|hey|ok(?:ay)?|aurora|so|um)[,\s!]+)*"
    r"(?:rem(?:i|e|a)?nd\b|yaad\b|set\s+(?:a\s+)?reminder|remember\b|"
    r"add\b|(?:dont|don'?t|do\s+not)\s+forget)",
    caseSensitive: false,
  ).hasMatch(lower)) {
    return const MealParseOutcome(matched: false);
  }
  // "250 ko momo" is money ("ko" = for Rs 250), never a list of 250 items.
  if (RegExp(r'\b\d[\d,]*\s+ko\s', caseSensitive: false).hasMatch(lower)) {
    return const MealParseOutcome(matched: false);
  }
  final bool strongVerb = RegExp(
    r'\b(had|ate|eaten|eat|eating|having|drank|drinking|drink|khaye|khayo|piyo|piye|took(?=\s+\d))\b',
    caseSensitive: false,
  ).hasMatch(lower);
  final bool mealHeader = RegExp(
    r'^\s*(?:breakfast|brunch|lunch|dinner|supper|snack)\s*'
    r'(?::|-|–|—|was\b|is\b)',
    caseSensitive: false,
  ).hasMatch(lower);
  if (!strongVerb && !mealHeader) {
    return const MealParseOutcome(matched: false);
  }
  if (!strongVerb &&
      RegExp(
        r'^\s*(?:add|remind|remember|forget|spent|paid|got)\b',
        caseSensitive: false,
      ).hasMatch(lower)) {
    return const MealParseOutcome(matched: false);
  }

  // "i drank 2 glasses of water" logs the user's water habit when they have
  // one; the habit log parser runs after this one.
  if (context.habitNames.isNotEmpty &&
      context.habitNames.any((String name) => habitNameInText(text, name))) {
    return const MealParseOutcome(matched: false);
  }

  final List<AgentSpan> ranges = <AgentSpan>[];
  void blankPattern(RegExp pattern) {
    for (final RegExpMatch match in pattern.allMatches(text)) {
      ranges.add(AgentSpan(match.start, match.end));
    }
  }

  blankPattern(
    RegExp(
      r'\b(?:had|ate|eaten|eat|eating|having|drank|drinking|drink|khaye|khayo|piyo|piye|took(?=\s+\d))\b',
      caseSensitive: false,
    ),
  );
  blankPattern(
    RegExp(
      r'\b(?:for|at)\s+(?:breakfast|brunch|lunch|dinner|supper|snack)\b',
      caseSensitive: false,
    ),
  );
  blankPattern(
    RegExp(
      r'^\s*(?:breakfast|brunch|lunch|dinner|supper|snack)\s*'
      r'(?::|-|–|—|was\b|is\b)?',
      caseSensitive: false,
    ),
  );
  blankPattern(
    RegExp(
      r'\b(?:i|we|ma|malai|mero|just|already|today|yesterday|please|log|logged|add|added|'
      r'record|recorded|um|so|hey|hi|hello|ok|okay|aurora|really|actually)\b',
      caseSensitive: false,
    ),
  );
  blankPattern(
    RegExp(
      r'\b(?:to|in|on)\s+(?:my\s+|the\s+)?(?:food\s+)?'
      r'(?:diary|log|list|tracker)\b',
      caseSensitive: false,
    ),
  );
  blankPattern(
    RegExp(
      r'\b(?:breakfast|brunch|lunch|dinner|supper|snack)\b',
      caseSensitive: false,
    ),
  );
  final RegExpMatch? punctuation = RegExp(r'[.!?,;:]+\s*$').firstMatch(text);
  if (punctuation != null) {
    ranges.add(AgentSpan(punctuation.start, punctuation.end));
  }

  // Day and time words ("aaja", "bholi", "beluka 9 baje") are not food.
  final ParsedWhen? when = parseWhen(text, now);
  if (when != null) {
    ranges.addAll(when.covered);
  }

  final String blanked = blankRanges(text, ranges);
  final AgentSpan? titleSpan = nonBlankSpan(blanked);
  final String foodPhrase = collapseWhitespace(blanked);
  if (foodPhrase.isEmpty) {
    return _unknownMeal;
  }

  final FoodIndex index = FoodIndex(context.foodEntries);
  final List<MealItem> items = <MealItem>[];
  for (final String chunk in _splitFoodPhrase(foodPhrase, index)) {
    final MealItem? item = _itemFromChunk(chunk, index);
    if (item != null && item.name.isNotEmpty) {
      items.add(item);
    }
  }
  // Twenty or more of one thing is a typo or a wrong reading, not a meal.
  if (items.isEmpty || items.any((MealItem item) => item.quantity > 20)) {
    return _unknownMeal;
  }

  final MealType type = _explicitMealType(text) ?? mealTypeForHour(now.hour);
  return MealParseOutcome(
    matched: true,
    result: AddMeal(
      items: List<MealItem>.unmodifiable(items),
      mealType: type,
      spans: AgentSpans(title: titleSpan),
    ),
  );
}

/// Where the food's name ends in "log a Lays chips too idk the amount but it
/// was 50 Rs in Nepal".
final RegExp _afterFoodName = RegExp(
  r"\s*(?:[,;.!]|\b(?:too|also|as\s+well|idk|dunno|not\s+sure|no\s+idea|"
  r"i\s+(?:do\s+not|don'?t|dont)|but|it|which|that|"
  r"for|from|worth|costs?|costing|today|just\s+now)\b|"
  r"\b(?:rs\.?|npr|inr)\s*\d|\d[\d,.]*\s*(?:rs|npr|inr|rupees?)\b).*$",
  caseSensitive: false,
);

/// The built-in values for the known food [name] is or ends with ("Lays
/// chips" is chips), kept under its own name and marked as an estimate.
/// Null when no food is known, or the food has no calories.
/// With [exactOnly], only the whole name counts: "diet coke" is not coke.
MealItem? estimateByName(
  String name,
  double quantity, {
  List<FoodEntry> extras = const <FoodEntry>[],
  bool exactOnly = false,
}) {
  final FoodIndex index = FoodIndex(extras);
  final List<String> words = collapseWhitespace(name).split(' ');
  FoodEntry? entry = index.matchWithin(name);
  for (int i = 1; !exactOnly && entry == null && i < words.length; i++) {
    entry = index.lookup(words.sublist(i).join(' '));
  }
  if (entry == null || entry.kcal <= 0) return null;
  // A large number is grams or a typing slip, not that many servings.
  final double q = quantity > 20 ? 1 : quantity;
  return MealItem(
    name: name,
    quantity: q,
    kcal: entry.kcal * q,
    protein: entry.protein * q,
    carbs: entry.carbs * q,
    fat: entry.fat * q,
    estimated: true,
  );
}

/// "log a Lays chips too, it was 50 Rs": a food said after "log", with its
/// price as spending when one was said. [rest] is what follows the verb.
/// Null unless every food named is known.
LocalAgentResult? parseFoodLog(
  String text,
  String rest,
  DateTime now,
  LocalAgentContext context,
) {
  final String phrase = rest.replaceFirst(_afterFoodName, '').trim();
  if (phrase.isEmpty) return null;
  final FoodIndex index = FoodIndex(context.foodEntries);
  final List<MealItem> items = <MealItem>[];
  for (final String chunk in _splitFoodPhrase(phrase, index)) {
    final MealItem? read = _itemFromChunk(chunk, index);
    // A weight cannot be turned into servings, so it stays unknown.
    if (read == null ||
        read.quantity > 20 ||
        _parseQuantity(_cleanChunk(chunk)).measured) {
      return null;
    }
    final MealItem? item = estimateByName(
      read.name,
      read.quantity,
      extras: context.foodEntries,
    );
    if (item == null) return null;
    items.add(item);
  }
  if (items.isEmpty) return null;
  final AddMeal meal = AddMeal(
    items: List<MealItem>.unmodifiable(items),
    mealType: _explicitMealType(text) ?? mealTypeForHour(now.hour),
  );
  final (int, String)? price = saidPrice(rest);
  if (price == null) return meal;
  return Several(
    results: <LocalAgentResult>[
      meal,
      AddSpending(
        amountMinorUnits: price.$1,
        category: 'Eating out',
        note: items.map((MealItem i) => i.name).join(', '),
        day: dateOnly(now),
        currency: price.$2,
      ),
    ],
  );
}
