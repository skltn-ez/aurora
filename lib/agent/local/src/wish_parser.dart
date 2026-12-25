/// The built-in reader for the wishlist.
///
/// A message is only read when the whole of it is about a wish: saving for
/// something, putting money aside for a wish that already exists, taking
/// money back, or asking about the wishlist. Anything else is left to the
/// other parsers.
library;

import 'food_index.dart';
import 'models.dart';
import 'money_parser.dart';
import 'text_utils.dart';

/// Amount with an optional leading currency and a k/thousand/lakh/crore
/// suffix. Groups: 1 number, 2 suffix.
const String _amountSrc =
    r'(?:(?:rs\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|euros?|pounds?)\s*|'
    r'[$€£]\s*)?'
    r'(\d[\d,]*(?:\.\d{1,2})?)'
    r'(?:\s*(k|thousands?|lakhs?|crores?)\b)?';

const String _wordNumber =
    r'(?:\d{1,2}|an?|one|two|three|four|five|six|seven|eight|nine|ten|'
    r'eleven|twelve)';

int _multiplierOf(String suffix) => switch (suffix.toLowerCase()) {
  'k' || 'thousand' || 'thousands' => 1000,
  'lakh' || 'lakhs' => 100000,
  _ => 10000000,
};

int? _scaledMinorUnits(String number, int multiplier) {
  final String cleaned = number.replaceAll(',', '');
  final List<String> parts = cleaned.split('.');
  final String digits = parts[0] + (parts.length > 1 ? parts[1] : '');
  final int value = int.tryParse(digits) ?? 0;
  final int denominator = parts.length > 1
      ? (parts[1].length == 1 ? 10 : 100)
      : 1;
  final int numerator = value * multiplier * 100;
  return (numerator + denominator ~/ 2) ~/ denominator;
}

int? _amountOf(String number, String? suffix) => suffix == null
    ? parseMinorUnits(number)
    : _scaledMinorUnits(number, _multiplierOf(suffix));

int? _monthCount(String raw) {
  final String low = raw.toLowerCase();
  if (low == 'a' || low == 'an' || low == 'one') return 1;
  final int? digits = int.tryParse(low);
  if (digits != null) return digits;
  const Map<String, int> words = <String, int>{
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
  };
  return words[low];
}

/// The plan of a wish counts whole months, this one included. A few days or
/// weeks are this month; longer ones are rounded up. Null for no time at all.
int? _planMonths(int count, String unit) {
  if (count < 1) return null;
  final String u = unit.toLowerCase();
  final int months = u.startsWith('year')
      ? count * 12
      : u.startsWith('month')
      ? count
      : ((u.startsWith('week') ? count * 7 : count) + 29) ~/ 30;
  return months > 60 ? 60 : months;
}

const String _spanUnit = r'(days?|weeks?|months?|years?)';

/// "with in a week" is how "within a week" is often typed or heard.
String _joinWithin(String text) =>
    text.replaceAll(RegExp(r'\bwith\s+in\b', caseSensitive: false), 'within');

String _clean(String text) => text
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[.!?]+$'), '')
    .trim();

Set<String> _tokens(String text) => {
  for (final String t in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
    if (t.length >= 2 && !_stopWords.contains(t)) t,
};

const Set<String> _stopWords = <String>{
  'the',
  'my',
  'a',
  'an',
  'to',
  'for',
  'of',
  'on',
  'in',
  'and',
  'please',
  'wish',
  'wishlist',
  'it',
  'that',
  'this',
};

bool _matchesName(String words, String name) {
  final Set<String> want = _tokens(words);
  final Set<String> have = _tokens(name);
  if (want.isEmpty || have.isEmpty) return false;
  return want.every(
    (String w) => have.any((String h) => h == w || h.startsWith(w)),
  );
}

bool _wishExists(String words, List<String> wishNames) =>
    wishNames.any((String name) => _matchesName(words, name));

String _cleanName(String raw) {
  String name = raw.trim();
  name = name
      .replaceFirst(
        RegExp(r'^(?:(?:a|an|the|my)\s+)+', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'^[\s,:;-]+|[\s,:;.!?-]+$'), '');
  // Keep "new phone" and "new laptop" reading naturally.
  name = name.replaceFirst(
    RegExp(r'^(?:(?:for|at|to|in|on|of)\s+)+', caseSensitive: false),
    '',
  );
  name = name.replaceAll(RegExp(r'[\s,]+$'), '');
  name = name.replaceFirst(
    RegExp(
      r'\s+(?:for|at|costs?|costing|worth|to|in|on)\s*$',
      caseSensitive: false,
    ),
    '',
  );
  name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (name.isEmpty) return '';
  if (name.length > 40) name = name.substring(0, 40).trim();
  // "iPhone" keeps its own capitals.
  if (RegExp(r'^[a-z][A-Z]').hasMatch(name)) return name;
  return capitalizeFirst(name);
}

String _cleanWishName(String raw) {
  String name = raw.trim();
  name = name.replaceFirst(
    RegExp(r'^(?:(?:a|an|the|my)\s+)+', caseSensitive: false),
    '',
  );
  name = name.replaceFirst(
    RegExp(r'^(?:new|another)\s+(?=[a-z])', caseSensitive: false),
    '',
  );
  name = name.replaceAll(RegExp(r'^[\s,:;-]+|[\s,:;.!?-]+$'), '');
  // "iPhone" keeps its own capitals.
  if (RegExp(r'^[a-z][A-Z]').hasMatch(name)) return name;
  return capitalizeFirst(name);
}

/// "I want you to remind me at 5", "I want a timer", "I want more sleep":
/// wanting something from Aurora or from the day, not a thing to save for.
final RegExp _notAThing = RegExp(
  r'^(?:you|to|it|that|this|these|those|them|him|her|more|less|some|any|'
  r'no|nothing|something|everything|all|help|out|in|back|everyone|people)\b|'
  r'\b(?:remind(?:er)?s?|timer|alarm|countdown|task|habit|note|budget|'
  r'today|tonight|tomorrow|yesterday|daily|weekly|'
  r'(?:mon|tues|wednes|thurs|fri|satur|sun)days?|'
  r'(?:min(?:ute)?|hour|day|week)s?|breakfast|lunch|dinner|snack|'
  r'k?cal(?:ories)?|protein)\b|'
  r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?m\b|\b\d{1,2}:\d{2}\b',
  caseSensitive: false,
);

/// Whether [m] in [text] is written as a price and is not a part of the
/// name, like the number in "iPhone 17".
bool _isPrice(String text, RegExpMatch m) {
  final String written = m.group(0)!;
  if (m.group(2) != null || written.contains(',')) return true;
  if (!RegExp(r'^\d').hasMatch(written)) return true;
  if (RegExp(
    r'\b(?:for|at|costs?|costing|worth|priced?|is|around|about|of)\s*$',
    caseSensitive: false,
  ).hasMatch(text.substring(0, m.start))) {
    return true;
  }
  final double value = double.tryParse(m.group(1)!) ?? 0;
  return value >= 1000 && text.substring(m.end).trim().isEmpty;
}

/// Reads a whole message that is about a wishlist wish. Null when it is not.
LocalAgentResult? parseWish(
  String text, {
  List<String> wishNames = const <String>[],
  List<FoodEntry> foodEntries = const <FoodEntry>[],
}) {
  final String rest = _joinWithin(_clean(text));
  if (rest.isEmpty) return null;

  final LocalAgentResult? question = _question(rest);
  if (question != null) return question;

  // Adding a wish from the ways the user can open it.
  final RegExpMatch? buying = RegExp(
    "^(?:i\\s+want\\s+to\\s+buy|i'd\\s+like\\s+to\\s+buy|"
    "i\\s+would\\s+like\\s+to\\s+buy|i\\s+want|i'd\\s+like|"
    "i\\s+would\\s+like|i\\s+wish\\s+for)\\s+"
    r'(?:an?\s+|the\s+|my\s+)?(.+)$',
    caseSensitive: false,
  ).firstMatch(rest);
  final RegExpMatch? saving = RegExp(
    r'^(?:save\s+up\s+for|saving\s+for|save\s+towards|saving\s+towards)'
    r'\s+(?:an?\s+|the\s+|my\s+)?(.+)$',
    caseSensitive: false,
  ).firstMatch(rest);
  final RegExpMatch? listed = RegExp(
    r'^add\s+(?:an?\s+|the\s+|my\s+)?(.+?)\s+'
    r'(?:to|into|on|in)\s+(?:my\s+|the\s+)?wish\s*list$',
    caseSensitive: false,
  ).firstMatch(rest);

  if (buying != null || saving != null || listed != null) {
    final String body =
        (listed?.group(1) ?? buying?.group(1) ?? saving!.group(1)!).trim();
    // "I want to call mum" and "I want to wash the car" are tasks, not wishes.
    if (buying != null &&
        saving == null &&
        listed == null &&
        _notAThing.hasMatch(body)) {
      return null;
    }
    final AddWish? wish = _readWishBody(
      body,
      wholeMessage: listed != null || saving != null,
      foodEntries: foodEntries,
    );
    if (wish != null) return wish;
    // "I want a coffee" with no price stays as it was before.
    if (listed == null && saving == null) return null;
  }

  // Putting money aside for a wish that already exists.
  final RegExpMatch? setAside = RegExp(
    '^(?:put|set\\s+aside|save|saved|add|put\\s+aside)\\s+'
    '(?:aside\\s+)?$_amountSrc\\s*(?:aside\\s+)?'
    r'(?:for|towards?|to|into)\s+(?:my\s+|the\s+)?(.+)$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (setAside != null) {
    final int? minor = _amountOf(setAside.group(1)!, setAside.group(2));
    final String name = setAside.group(3)!.trim();
    if (minor != null && minor > 0 && _wishExists(name, wishNames)) {
      return WishMoney(name: _cleanWishName(name), amountMinor: minor);
    }
    return null;
  }

  // Taking money back from a wish.
  final RegExpMatch? takeBack = RegExp(
    '^(?:take|took|pull|withdraw)\\s+$_amountSrc\\s+'
    r'(?:back\s+)?(?:from|out\s+of|off)\s+(?:my\s+|the\s+)?(.+)$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (takeBack != null) {
    final int? minor = _amountOf(takeBack.group(1)!, takeBack.group(2));
    final String name = takeBack.group(3)!.trim();
    if (minor != null && minor > 0 && _wishExists(name, wishNames)) {
      return WishMoney(
        name: _cleanWishName(name),
        amountMinor: minor,
        back: true,
      );
    }
    return null;
  }

  return null;
}

AddWish? _readWishBody(
  String body, {
  required bool wholeMessage,
  required List<FoodEntry> foodEntries,
}) {
  final RegExpMatch? each = RegExp(
    ',?\\s*(?:(?:at|saving|with|for|of)\\s+)?$_amountSrc\\s*'
    r'(?:a|per|each|every|/)\s*month(?:ly)?\b',
    caseSensitive: false,
  ).firstMatch(body);
  final RegExpMatch? span = RegExp(
    ',?\\s*(?:(?:in|within|over|for|by)\\s+)?($_wordNumber)\\s*'
    '$_spanUnit\\b',
    caseSensitive: false,
  ).firstMatch(body);

  int? monthly;
  int? months;
  String left = body;
  if (each != null) {
    monthly = _amountOf(each.group(1)!, each.group(2));
    left = left.replaceRange(each.start, each.end, ' ');
  }
  if (span != null) {
    // Remove the span from the same text by finding it again in [left].
    final RegExp spanAgain = RegExp(
      ',?\\s*(?:(?:in|within|over|for|by)\\s+)?($_wordNumber)\\s*'
      '$_spanUnit\\b',
      caseSensitive: false,
    );
    final RegExpMatch? again = spanAgain.firstMatch(left);
    if (again != null) {
      final int? count = _monthCount(again.group(1)!);
      if (count != null) {
        months = _planMonths(count, again.group(2)!);
      }
      left = left.replaceRange(again.start, again.end, ' ');
    }
  }

  int? price;
  final List<RegExpMatch> amounts = RegExp(
    '(?:(?:rs\\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|euros?|pounds?)\\s*|'
    r'[$€£]\s*)?'
    r'(\d[\d,]*(?:\.\d{1,2})?)'
    r'(?:\s*(k|thousands?|lakhs?|crores?)\b)?',
    caseSensitive: false,
  ).allMatches(left).where((RegExpMatch m) => _isPrice(left, m)).toList();
  if (amounts.isNotEmpty) {
    final RegExpMatch last = amounts.last;
    price = _amountOf(last.group(1)!, last.group(2));
    left = left.replaceRange(last.start, last.end, ' ');
  }

  final String name = _cleanName(left);
  if (name.isEmpty) return null;

  // "for free" is not a price.
  if (price == null &&
      monthly == null &&
      months == null &&
      RegExp(r'\bfree\b', caseSensitive: false).hasMatch(body)) {
    return null;
  }

  // "I want a coffee": food with no price or plan is not a wish.
  if (!wholeMessage && price == null && monthly == null && months == null) {
    if (FoodIndex(foodEntries).lookup(name) != null) return null;
  }
  if (price != null && price <= 0) return null;
  if (monthly != null && monthly <= 0) return null;

  return AddWish(
    name: name,
    priceMinor: price,
    months: months,
    monthlyMinor: monthly,
  );
}

LocalAgentResult? _question(String rest) {
  final String low = rest.toLowerCase();
  // "what am I saving for?", "show my wishlist", "what's on my wishlist".
  if (RegExp(
    '^(?:what\\s+am\\s+i\\s+saving\\s+(?:up\\s+)?for|'
    'what\\s+are\\s+my\\s+wishes|'
    "what(?:[\\u2019']s|\\s+is)\\s+(?:on\\s+)?my\\s+wish\\s*list|"
    r'(?:show|list|see|tell\s+me|give\s+me)(?:\s+me)?\s+'
    r'(?:my\s+|the\s+)?wish\s*list|'
    r'my\s+wish\s*list|'
    r'show\s+(?:me\s+)?my\s+wishes)$',
  ).hasMatch(low)) {
    return const WishQuestion();
  }

  // "how much have I saved for the phone?"
  final RegExpMatch? saved = RegExp(
    r'^how\s+much\s+(?:have\s+i|did\s+i|is|do\s+i\s+have)\s+'
    r'(?:saved|save|put\s+aside|set\s+aside|got\s+saved)'
    r'(?:\s+so\s+far|\s+up)?\s+'
    r'(?:for|towards)\s+(?:my\s+|the\s+)?(.+)$',
  ).firstMatch(low);
  if (saved != null) {
    final String name = _cleanWishName(saved.group(1)!);
    if (name.isNotEmpty) return WishQuestion(name: name);
  }
  return null;
}

/// The plan fields a short answer adds to a wish question. Null when the
/// message is not an answer to either wish question.
({int? amountMinor, bool monthly, int? months})? parseWishAnswer(String text) {
  final String rest = _joinWithin(_clean(text)).replaceFirst(
    RegExp(
      "^(?:please|ok|okay|well|it's|its|about|around|roughly|"
      'put|set|save|take|add)\\s+',
      caseSensitive: false,
    ),
    '',
  );
  if (rest.isEmpty) return null;

  // "80,000 in 8 months": the price and the time in one answer.
  final RegExpMatch? both = RegExp(
    '^($_amountSrc)\\s*,?\\s*(?:in|within|over|for|by|and)\\s+'
    '($_wordNumber\\s*(?:days?|weeks?|months?|years?))\$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (both != null) {
    final int? minor = _amountOf(both.group(2)!, both.group(3));
    final int? months = parseWishAnswer(both.group(4)!)?.months;
    if (minor == null || minor <= 0 || months == null) return null;
    return (amountMinor: minor, monthly: false, months: months);
  }

  // "8 months", "a year", "in 2 years".
  final RegExpMatch? span = RegExp(
    '^(?:in|within|over|for|by|about)?\\s*($_wordNumber)\\s*$_spanUnit\$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (span != null) {
    final int? count = _monthCount(span.group(1)!);
    final int? months = count == null
        ? null
        : _planMonths(count, span.group(2)!);
    if (months == null) return null;
    return (amountMinor: null, monthly: false, months: months);
  }

  // "5,000 a month", "5,000 monthly".
  final RegExpMatch? rate = RegExp(
    '^$_amountSrc\\s*(?:a|per|each|every|/)\\s*month(?:ly)?\$|'
    '^$_amountSrc\\s+monthly\$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (rate != null) {
    final int? minor = _amountOf(rate.group(1)!, rate.group(2));
    if (minor == null || minor <= 0) return null;
    return (amountMinor: minor, monthly: true, months: null);
  }

  // A bare amount: the price while the price is missing, otherwise the
  // monthly amount.
  final RegExpMatch? bare = RegExp(
    '^(?:rs\\.?\\s*|npr\\s*|[\$€£]\\s*)?$_amountSrc\$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (bare != null) {
    final int? minor = _amountOf(bare.group(1)!, bare.group(2));
    if (minor == null || minor <= 0) return null;
    return (amountMinor: minor, monthly: false, months: null);
  }
  return _looseWishAnswer(rest);
}

/// Words that may stand around a price or a time without changing them.
const Set<String> _answerWords = <String>{
  'a', 'about', 'and', 'approximately', 'around', 'be', 'buy', 'cost', //
  'costs', 'get', 'guess', 'have', 'i', 'is', 'it', "it's", 'its', 'just',
  'like', 'maybe', 'need', 'ok', 'okay', 'only', 'perhaps', 'please',
  'price', 'probably', 'roughly', 'rupees', 'should', 'so', 'take',
  'takes', 'the', 'then', 'think', 'time', 'to', 'want', 'well', 'will',
  'would',
};

/// "within a week and the price is maybe 200": a price and a time in any
/// order, or one of them, in a sentence that says nothing else.
({int? amountMinor, bool monthly, int? months})? _looseWishAnswer(String rest) {
  String left = rest;
  int? months;
  final RegExpMatch? named = RegExp(
    r'\b(?:by\s+|in\s+|within\s+)?(this\s+(?:week|month)|next\s+(?:week|month))\b',
    caseSensitive: false,
  ).firstMatch(left);
  final RegExpMatch? span = RegExp(
    '\\b(?:(?:in|within|over|for|by)\\s+)?($_wordNumber)\\s*$_spanUnit\\b',
    caseSensitive: false,
  ).firstMatch(left);
  if (named != null) {
    final String said = named.group(1)!.toLowerCase();
    months = said.startsWith('next') && said.endsWith('month') ? 2 : 1;
    left = left.replaceRange(named.start, named.end, ' ');
  } else if (span != null) {
    final int? count = _monthCount(span.group(1)!);
    months = count == null ? null : _planMonths(count, span.group(2)!);
    if (months == null) return null;
    left = left.replaceRange(span.start, span.end, ' ');
  }

  int? minor;
  final RegExpMatch? amount = RegExp(
    _amountSrc,
    caseSensitive: false,
  ).firstMatch(left);
  if (amount != null) {
    minor = _amountOf(amount.group(1)!, amount.group(2));
    if (minor == null || minor <= 0) return null;
    left = left.replaceRange(amount.start, amount.end, ' ');
  }
  if (minor == null && months == null) return null;
  final Iterable<String> words = left
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .split(RegExp(r'[\s,;:.]+'))
      .where((String w) => w.isNotEmpty);
  if (!words.every(_answerWords.contains)) return null;
  return (amountMinor: minor, monthly: false, months: months);
}
