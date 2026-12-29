/// Internal money parsing for the local agent.
library;

import 'models.dart';
import 'text_utils.dart';
import 'time_parser.dart';

class _AmountMatch {
  const _AmountMatch({
    required this.span,
    required this.minorUnits,
    required this.explicitCurrency,
  });

  final AgentSpan span;
  final int minorUnits;
  final String? explicitCurrency;
}

int? parseMinorUnits(String raw) {
  final String cleaned = raw.replaceAll(',', '').trim();
  if (cleaned.isEmpty) {
    return null;
  }
  final List<String> parts = cleaned.split('.');
  if (parts.length > 2) {
    return null;
  }
  final int? whole = int.tryParse(parts[0]);
  if (whole == null || whole < 0) {
    return null;
  }
  String fraction = parts.length == 2 ? parts[1] : '';
  if (fraction.length > 2) {
    return null;
  }
  fraction = fraction.padRight(2, '0');
  final int? cents = int.tryParse(fraction);
  if (cents == null) {
    return null;
  }
  return whole * 100 + cents;
}

String? _normalizeCurrency(String? token) {
  if (token == null) {
    return null;
  }
  final String raw = token.toLowerCase().replaceAll('.', '').trim();
  if (raw == 'rs' ||
      raw == 'npr' ||
      raw == 'inr' ||
      raw == 'rupee' ||
      raw == 'rupees') {
    return 'Rs';
  }
  if (raw == r'$' || raw == 'usd' || raw == 'dollar' || raw == 'dollars') {
    return r'$';
  }
  if (raw == '€' || raw == 'eur' || raw == 'euro' || raw == 'euros') {
    return '€';
  }
  if (raw == '£' || raw == 'gbp' || raw == 'pound' || raw == 'pounds') {
    return '£';
  }
  return token.trim();
}

final RegExp _amountPattern = RegExp(
  r'(?:(rs\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|euros?|pounds?)\s*|'
  r'([$€£])\s*)?'
  r'(\d[\d,]*(?:\.\d{1,2})?)'
  r'(?:\s*(k|thousands?|lakhs?|crores?)\b)?'
  r'(?:\s*(rs\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|euros?|pounds?|[$€£]))?',
  caseSensitive: false,
);

int _multiplierOf(String suffix) {
  return switch (suffix.toLowerCase()) {
    'k' || 'thousand' || 'thousands' => 1000,
    'lakh' || 'lakhs' => 100000,
    _ => 10000000, // crore / crores
  };
}

/// The clarification question for a number followed by a conflicting scale.
/// A value of 1000 or more followed by a scale word can mean either the
/// number itself or that number multiplied by the scale.
String? unclearAmountSuggestion(String text) {
  final RegExp pattern = RegExp(
    r'\b(\d[\d,]*(?:\.\d{1,2})?)\s*(k|thousands?|lakhs?|crores?)\b',
    caseSensitive: false,
  );
  for (final RegExpMatch match in pattern.allMatches(text)) {
    final num? amount = num.tryParse(match.group(1)!.replaceAll(',', ''));
    if (amount == null || amount < 1000) {
      continue;
    }
    final int multiplier = _multiplierOf(match.group(2)!);
    return 'Did you mean ${_formatClarificationAmount(amount)} or '
        '${_formatClarificationAmount(amount * multiplier)}?';
  }
  return null;
}

String _formatClarificationAmount(num value) {
  final String raw = value == value.roundToDouble()
      ? value.toInt().toString()
      : value
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
  final List<String> parts = raw.split('.');
  final String whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match _) => ',',
  );
  return parts.length == 1 ? whole : '$whole.${parts.last}';
}

/// Minor units for "1.5k", "2 lakh", "1.25 crore" — integer math only.
int _scaledMinorUnits(String number, int multiplier) {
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

bool _isAlphaNumeric(int code) {
  return (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122);
}

String? _nextWord(String text, int offset) {
  final RegExpMatch? match = RegExp(r'^\s*([A-Za-z]+)')
      .firstMatch(text.substring(offset));
  return match?.group(1)?.toLowerCase();
}

_AmountMatch? _findAmount(String text, String primaryVerb) {
  for (final RegExpMatch match in _amountPattern.allMatches(text)) {
    if (match.start > 0) {
      final int before = text.codeUnitAt(match.start - 1);
      if (_isAlphaNumeric(before) || before == 58 || before == 46) {
        continue;
      }
    }
    if (match.end < text.length) {
      final int after = text.codeUnitAt(match.end);
      if (_isAlphaNumeric(after) || after == 58) {
        continue;
      }
    }
    final String? preWord = match.group(1);
    final String? preSymbol = match.group(2);
    final String number = match.group(3)!;
    final String? multiplier = match.group(4);
    final String? post = match.group(5);
    final int? minor = multiplier == null
        ? parseMinorUnits(number)
        : _scaledMinorUnits(number, _multiplierOf(multiplier));
    if (minor == null) {
      continue;
    }
    final String? currency = _normalizeCurrency(preWord ?? preSymbol ?? post);
    final bool hadCurrency = currency != null;
    final String? next = _nextWord(text, match.end);
    const Set<String> timeUnits = <String>{
      'hour',
      'hours',
      'minute',
      'minutes',
      'min',
      'mins',
      'day',
      'days',
      'week',
      'weeks',
      'month',
      'months',
      'year',
      'years',
      'time',
      'times',
    };
    if (next != null && timeUnits.contains(next)) {
      continue;
    }
    if (primaryVerb == 'bought' && !hadCurrency) {
      const Set<String> prepositions = <String>{
        'on',
        'for',
        'of',
        'in',
        'at',
        'from',
        'to',
      };
      if (next != null && !prepositions.contains(next)) {
        continue;
      }
    }
    if (primaryVerb == 'got' && !hadCurrency) {
      const Set<String> prepositions = <String>{
        'on',
        'for',
        'of',
        'in',
        'at',
        'from',
        'to',
      };
      if (next != null && !prepositions.contains(next)) {
        continue;
      }
    }
    return _AmountMatch(
      span: AgentSpan(match.start, match.end),
      minorUnits: minor,
      explicitCurrency: currency,
    );
  }
  return null;
}

String _spendingCategory(String note, LocalAgentContext context) {
  final String low = note.toLowerCase();
  for (final String custom in context.customCategories) {
    if (custom.trim().isNotEmpty && low.contains(custom.toLowerCase())) {
      return custom;
    }
  }
  final RegExp groceries = RegExp(
    r'grocer|vegetable|rice|milk|egg|fruit|market|bazar|bazaar|kirana|soap|bread|dal|lentil|'
    r'supermarket|food',
    caseSensitive: false,
  );
  if (groceries.hasMatch(low)) {
    return 'Groceries';
  }
  final RegExp eatingOut = RegExp(
    r'lunch|dinner|breakfast|coffee|tea|chai|chiya|chiyaa|snack|momo|pizza|restaurant|cafe|'
    r'eating|burger|sandwich',
    caseSensitive: false,
  );
  if (eatingOut.hasMatch(low)) {
    return 'Eating out';
  }
  final RegExp travel = RegExp(
    r'taxi|bus|fuel|petrol|ride|parking|transport|train|uber|auto|'
    r'flight',
    caseSensitive: false,
  );
  if (travel.hasMatch(low)) {
    return 'Transport';
  }
  final RegExp bills = RegExp(
    r'bill|rent|internet|wi-?fi|electric|water|phone|recharge|top-?up|gas|'
    r'utility|data pack',
    caseSensitive: false,
  );
  if (bills.hasMatch(low)) {
    return 'Bills';
  }
  final RegExp shopping = RegExp(
    r'shoes?|sandals?|clothes|clothing|kapada|dress|shirt|jeans|jacket|'
    r'laptop|charger|headphones?|earbuds|gadget|monitor|keyboard|tablet',
    caseSensitive: false,
  );
  if (shopping.hasMatch(low)) {
    // Use the user's own "Shopping" category when they have one.
    for (final String custom in context.customCategories) {
      if (custom.trim().toLowerCase() == 'shopping') {
        return custom;
      }
    }
    return 'Other';
  }
  // Never a silent "Fun" guess.
  return 'Other';
}

/// Amount with optional currency and k/thousand/lakh/crore multiplier, used
/// by the verb-less short forms ("250 for momo", "taxi 300"). Group order:
/// 1 lead currency, 2 number, 3 multiplier, 4 trail currency.
const String _amtSrc =
    r'((?:(?:rs\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|euros?|'
    r'pounds?)|[$€£])\s*)?'
    r'(\d[\d,]*(?:\.\d{1,2})?)'
    r'(?:\s*(k|thousands?|lakhs?|crores?)\b)?'
    r'(?:\s*((?:rs\.?|npr|inr|usd|eur|gbp|rupees?|dollars?|'
    r'euros?|pounds?)|[$€£]))?';

/// Words that commonly name a spending category, for "word amount".
const String _spendWordSrc =
    r'ice cream|cold coffee|masala chai|soft drink|'
    r'lunch|dinner|breakfast|coffee|tea|chai|snack|momo|pizza|cafe|'
    r'restaurant|burger|sandwich|juice|soda|beer|wine|dessert|'
    r'chocolate|cookie|cake|fries|samosa|biryani|noodles|icecream|'
    r'taxi|bus|cab|auto|rickshaw|uber|ola|train|flight|metro|fuel|'
    r'petrol|diesel|ticket|parking|ride|fare|toll|bill|bills|rent|'
    r'internet|wifi|phone|recharge|electricity|electric|gas|'
    r'groceries|grocery|vegetable|vegetables|fruits?|rice|milk|'
    r'bread|eggs?|market';

/// Groups for _amtSrc matches: number, multiplier and currency tokens.
({int? minor, String? currency}) _amtFromMatch(
  RegExpMatch match, {
  required int numberIndex,
  required int multiplierIndex,
  required int leadIndex,
  required int trailIndex,
}) {
  final String number = match.group(numberIndex)!;
  final String? mult = match.group(multiplierIndex);
  final int? minor = mult == null
      ? parseMinorUnits(number)
      : _scaledMinorUnits(number, _multiplierOf(mult));
  final String? currency = _normalizeCurrency(
    match.group(leadIndex) ?? match.group(trailIndex),
  );
  return (minor: minor, currency: currency);
}

/// Verb-less spending: "250 for momo", "lunch cost me 450", "taxi 300".
LocalAgentResult? _parseMoneyShortForm(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  String? note;
  int? minor;
  String? currency;

  // "<note> cost(s) me <amount>": groups 1 note, 2-5 amount parts.
  final RegExp costForm = RegExp(
    '^\\s*(.+?)\\s+costs?\\s+(?:me\\s+|us\\s+)?$_amtSrc'
    '\\s*[.!]?\\s*\$',
    caseSensitive: false,
  );
  // "<amount> for <note>": groups 1-4 amount parts, 5 note.
  final RegExp forForm = RegExp(
    '^\\s*$_amtSrc\\s+for\\s+(.+?)\\s*[.!]?\\s*\$',
    caseSensitive: false,
  );
  // "<spending word> <amount>", optionally with one word in front
  // ("water bill 500"). An amount in the middle of a sentence ("bus 42 at
  // 6") does not match because the amount must end the phrase.
  final RegExp wordForm = RegExp(
    '^\\s*(?:([a-zA-Z]+)\\s+)?($_spendWordSrc)\\s+'
    '$_amtSrc(?:\\s+(?:today|yesterday|tonight|tomorrow))?'
    '\\s*[.!]?\\s*\$',
    caseSensitive: false,
  );

  final RegExpMatch? cost = costForm.firstMatch(text);
  if (cost != null) {
    final amt = _amtFromMatch(
      cost,
      numberIndex: 3,
      multiplierIndex: 4,
      leadIndex: 2,
      trailIndex: 5,
    );
    note = collapseWhitespace(cost.group(1)!);
    minor = amt.minor;
    currency = amt.currency;
  }

  final RegExpMatch? forMatch = forForm.firstMatch(text);
  if (note == null && forMatch != null) {
    final amt = _amtFromMatch(
      forMatch,
      numberIndex: 2,
      multiplierIndex: 3,
      leadIndex: 1,
      trailIndex: 4,
    );
    note = collapseWhitespace(forMatch.group(5)!);
    minor = amt.minor;
    currency = amt.currency;
  }

  if (note == null) {
    final RegExpMatch? word = wordForm.firstMatch(text);
    if (word != null) {
      final amt = _amtFromMatch(
        word,
        numberIndex: 4,
        multiplierIndex: 5,
        leadIndex: 3,
        trailIndex: 6,
      );
      final String mid = word.group(1) ?? '';
      note = collapseWhitespace(
        '${mid.isEmpty ? '' : '$mid '}'
        '${word.group(2)}',
      );
      minor = amt.minor;
      currency = amt.currency;
    }
  }

  if (note == null ||
      minor == null ||
      note.trim().isEmpty ||
      !RegExp(r'[a-zA-Z]').hasMatch(note)) {
    return null;
  }

  final ParsedWhen? when = parseWhen(text, now, allowTimeOnly: false);
  DateTime day = dateOnly(now);
  if (when != null) {
    day = when.day;
  }
  return AddSpending(
    amountMinorUnits: minor,
    category: _spendingCategory(note, context),
    note: note,
    day: day,
    currency: currency ?? context.currency,
    spans: AgentSpans.none,
  );
}

String _incomeCategory(String note) {
  final String low = note.toLowerCase();
  if (RegExp(r'salary|wage|paycheck').hasMatch(low)) {
    return 'Salary';
  }
  if (RegExp(r'freelance|side\s+work|side\s+job').hasMatch(low)) {
    return 'Side work';
  }
  if (RegExp(r'\bgift\b').hasMatch(low)) {
    return 'Gift';
  }
  return 'Income';
}

/// Words that end the food name in "250 ko momo khaye": verbs and day words.
const Set<String> _koStopWords = <String>{
  'khaye',
  'khayo',
  'kinen',
  'kinyo',
  'kiney',
  'liyo',
  'bhayo',
  'lagyo',
  'aaja',
  'bholi',
  'beluka',
  'bihana',
  'sanjha',
  'ko',
  'le',
  'ma',
  'today',
  'yesterday',
  'tomorrow',
};

/// "aaja 250 ko momo khaye": "N ko FOOD" means Rs N was spent on that
/// food. Without a clear food name, null.
AddSpending? _parseKoSpend(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final RegExpMatch? match = RegExp(
    r'\b(\d[\d,]*(?:\.\d{1,2})?)\s+ko\s+([a-z]+(?:\s+[a-z]+){0,4})',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) {
    return null;
  }
  final int? minor = parseMinorUnits(match.group(1)!);
  if (minor == null || minor <= 0) {
    return null;
  }
  final List<String> words = match
      .group(2)!
      .toLowerCase()
      .split(' ')
      .takeWhile((String word) => !_koStopWords.contains(word))
      .toList();
  if (words.isEmpty) {
    return null;
  }
  final String note = words.join(' ');
  final ParsedWhen? when = parseWhen(text, now, allowTimeOnly: false);
  return AddSpending(
    amountMinorUnits: minor,
    category: _spendingCategory(note, context),
    note: note,
    day: when?.day ?? dateOnly(now),
    currency: context.currency,
  );
}

LocalAgentResult? parseMoney(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  // "add 500 income from freelancing": a record of money, with the verb "add"
  // in front. Only when a money word is present, so "add 500 to savings" stays
  // a task.
  final String trimmed =
      RegExp(
            r'^(?:add|log|record)\s+(?=(?:rs\.?\s*)?\d)',
            caseSensitive: false,
          ).hasMatch(text.trim()) &&
          RegExp(
            r'\b(?:income|received|earned|salary|spent|spend|bought|paid|kharcha)\b',
            caseSensitive: false,
          ).hasMatch(text)
      ? text.trim().replaceFirst(
          RegExp(r'^(?:add|log|record)\s+', caseSensitive: false),
          '',
        )
      : text.trim();
  final String lower = trimmed.toLowerCase();
  if (RegExp(
    r'^(?:please\s+|hey\s+)?(?:remind|add|remember|forget|mark|complete|'
    r'finished|done)\b',
  ).hasMatch(lower)) {
    return null;
  }
  if (RegExp(r'\b(?:every|daily)\b', caseSensitive: false).hasMatch(lower)) {
    return null;
  }
  if (RegExp(r'[?]\s*$').hasMatch(trimmed)) {
    return null;
  }

  final bool strongIncome =
      RegExp(
        r'\b(?:got\s+paid|got\s+(?:my\s+)?salary|received|earned|got\s+(?:rs\.?\s*)?\d[\d,.]*\s+from)\b',
        caseSensitive: false,
      ).hasMatch(lower) ||
      RegExp(r'\bincome\b(?!\s+tax)', caseSensitive: false).hasMatch(lower);
  final bool expenseVerb = RegExp(
    r'\b(?:spent|spend|paid|pay|bought|kharcha)\b',
    caseSensitive: false,
  ).hasMatch(lower);
  final bool salaryWord = RegExp(
    r'\bsalary\b',
    caseSensitive: false,
  ).hasMatch(lower);
  final bool isIncome = strongIncome || (salaryWord && !expenseVerb);
  if (!isIncome && !expenseVerb) {
    final AddSpending? koSpend = _parseKoSpend(trimmed, now, context);
    if (koSpend != null) {
      return koSpend;
    }
    return _parseMoneyShortForm(trimmed, now, context);
  }

  String primaryVerb = 'income';
  if (!isIncome) {
    if (RegExp(r'\bbought\b', caseSensitive: false).hasMatch(lower)) {
      primaryVerb = 'bought';
    } else if (RegExp(
      r'\b(?:spent|spend)\b',
      caseSensitive: false,
    ).hasMatch(lower)) {
      primaryVerb = 'spent';
    } else {
      primaryVerb = 'paid';
    }
  } else if (RegExp(r'\bgot\b', caseSensitive: false).hasMatch(lower) &&
      !strongIncome &&
      !salaryWord) {
    primaryVerb = 'got';
  }

  final _AmountMatch? amount = _findAmount(trimmed, primaryVerb);
  if (amount == null) {
    return null;
  }

  final List<AgentSpan> ranges = <AgentSpan>[amount.span];
  for (final RegExpMatch match in RegExp(
    r'\b(?:i|we|just|already|have|spent|spend|paid|pay|bought|buy|kharcha|'
    r'got\s+paid|got|received|earned)\b',
    caseSensitive: false,
  ).allMatches(trimmed)) {
    ranges.add(AgentSpan(match.start, match.end));
  }
  final RegExpMatch? punctuation = RegExp(r'[.!]+\s*$').firstMatch(trimmed);
  if (punctuation != null) {
    ranges.add(AgentSpan(punctuation.start, punctuation.end));
  }

  final ParsedWhen? dayMatch = parseWhen(trimmed, now, allowTimeOnly: false);
  DateTime day = dateOnly(now);
  if (dayMatch != null) {
    day = dayMatch.day;
    ranges.addAll(dayMatch.covered);
  }

  stripEdgeWords(
    trimmed,
    ranges,
    r'i|we|me|my|the|a|an|on|for|from|of|at|to|in|with|today|yesterday|ma|le|bhayo|'
    r'tonight|please|just|already|have|had|um|so|hey|ok|okay|aurora|really|'
    r'actually|income',
  );
  final String blanked = blankRanges(trimmed, ranges);
  final AgentSpan? noteSpan = nonBlankSpan(blanked);
  String note = collapseWhitespace(blanked);
  note = trimTrailingSentencePunctuation(note);
  if (note.isEmpty) {
    note = isIncome ? 'Income' : 'Spending';
  }

  final String category = isIncome
      ? _incomeCategory(note)
      : _spendingCategory(note, context);
  final String currency = amount.explicitCurrency ?? context.currency;
  final AgentSpans spans = AgentSpans(title: noteSpan, amount: amount.span);
  if (isIncome) {
    return AddIncome(
      amountMinorUnits: amount.minorUnits,
      category: category,
      note: note,
      day: day,
      currency: currency,
      spans: spans,
    );
  }
  return AddSpending(
    amountMinorUnits: amount.minorUnits,
    category: category,
    note: note,
    day: day,
    currency: currency,
    spans: spans,
  );
}

/// The one amount in [text] that names its currency ("50 Rs"), as minor
/// units and the currency, or null.
(int, String)? saidPrice(String text) {
  for (final RegExpMatch match in _amountPattern.allMatches(text)) {
    if (match.start > 0 && _isAlphaNumeric(text.codeUnitAt(match.start - 1))) {
      continue;
    }
    final String? currency = _normalizeCurrency(
      match.group(1) ?? match.group(2) ?? match.group(5),
    );
    if (currency == null) continue;
    final String? scale = match.group(4);
    final int? minor = scale == null
        ? parseMinorUnits(match.group(3)!)
        : _scaledMinorUnits(match.group(3)!, _multiplierOf(scale));
    if (minor != null && minor > 0) return (minor, currency);
  }
  return null;
}
