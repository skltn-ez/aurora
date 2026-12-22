/// Chooses the final sentence from a recognizer's ordered guesses.
///
/// The first guess is trusted unless the table below finds a word that sounds
/// alike in a context that makes the other word certain.
library;

import 'ports.dart';

/// One heard/meant pair and the nearby words that make [meant] certain.
///
/// The words are few on purpose, and each belongs to one side: "buy milk"
/// is certain, but "need milk by 5" must stay. Pairs whose wrong word also
/// makes sense in everyday sentences ("mail the doctor", "hear back") are
/// left out.
final class HeardRule {
  const HeardRule(
    this.heard,
    this.meant, {
    this.afterText = '',
    this.beforeText = '',
  });

  final String heard;
  final String meant;

  /// Space-separated words that may come right after the heard word.
  final String afterText;

  /// Space-separated words that may come right before it.
  final String beforeText;

  List<String> get after => _words(afterText);
  List<String> get before => _words(beforeText);

  static List<String> _words(String text) =>
      text.isEmpty ? const <String>[] : text.split(' ');
}

const List<HeardRule> kHeardRules = <HeardRule>[
  HeardRule(
    'watch',
    'wash',
    afterText: 'scooter bike motorbike motorcycle car dishes utensils plate plates cup cups spoons clothes laundry shirt shirts socks towel towels hair hands face bottle uniform shoes floor windows',
  ),
  HeardRule(
    'wash',
    'watch',
    afterText: 'match movie movies film show game race video videos tv series news cartoon football cricket',
  ),
  HeardRule('male', 'mail', afterText: 'letter letters package parcel'),
  HeardRule('male', 'meal', afterText: 'plan prep breakfast lunch dinner'),
  HeardRule(
    'by',
    'buy',
    afterText: 'milk bread eggs groceries vegetables fruit fruits rice dal oil sugar salt tea coffee ticket tickets medicine medicines soap shampoo gift shoes clothes flour meat chicken',
  ),
  HeardRule(
    'meat',
    'meet',
    afterText: 'me us him her them doctor dentist teacher boss manager client friend friends family team mum mom dad brother sister',
  ),
  HeardRule(
    'meet',
    'meat',
    afterText: 'curry',
    beforeText: 'buy cook eat fry grill',
  ),
  HeardRule('weak', 'week', beforeText: 'this next last every each'),
  HeardRule('week', 'weak', beforeText: 'too very so feel feeling'),
  HeardRule(
    'too',
    'two',
    afterText: 'people eggs apples bananas rotis cups glasses bottles plates books pens tickets tablets pills rupees hours minutes days times',
  ),
  HeardRule('two', 'too', afterText: 'much many late expensive cheap'),
  HeardRule(
    'pair',
    'pay',
    afterText: 'bill bills rent fee fees tax taxes loan emi tuition electricity water internet',
  ),
  HeardRule('pay', 'pair', afterText: 'shoes socks gloves jeans earrings'),
  HeardRule(
    'bred',
    'bread',
    afterText: 'butter jam',
    beforeText: 'buy eat brown white garlic',
  ),
  HeardRule('flower', 'flour', beforeText: 'wheat kilo kg'),
  HeardRule('flour', 'flower', afterText: 'bouquet pot vase'),
];

final Set<String> _smallWords = 'the a an my your his her its our their this that these those some any all each every one of with'
    .split(' ')
    .toSet();

final Set<String> _allowedAfter = <String>{
  ..._smallWords,
  ...('at on in by for to from with without before after until till since during around near into onto over under about off out up down back and or but then so because if when while than as today tomorrow yesterday tonight now soon later early daily weekly monthly yearly morning afternoon evening night am pm oclock monday tuesday wednesday thursday friday saturday sunday january february march april may june july august september october november december day days week weeks month months year years hour hours minute minutes is are was were be been being need needs needed should must can could will would might do does did have has had please again too also just really actually right very still not no yes')
      .split(' '),
};

/// Chooses the final sentence from [guesses], in the recognizer's order.
String pickHeard(List<SpeechGuess> guesses) {
  if (guesses.isEmpty) return '';
  final String first = guesses.first.text;
  if (first.trim().isEmpty) return first;
  final List<_Token> firstTokens = _tokenize(first);
  for (var i = 1; i < guesses.length; i++) {
    final String other = guesses[i].text;
    if (other.trim().isEmpty) continue;
    if (_otherWins(firstTokens, other)) {
      return _preserveCapitals(first, other);
    }
  }
  return _correctFirst(first);
}

class _Token {
  const _Token(this.raw, this.start, this.end);
  final String raw;
  final int start;
  final int end;
}

List<_Token> _tokenize(String text) => <_Token>[
  for (final RegExpMatch m in RegExp(r'\S+').allMatches(text))
    _Token(m.group(0)!, m.start, m.end),
];

String _core(String raw) {
  final RegExpMatch? m = RegExp(r"[A-Za-z0-9']+").firstMatch(raw);
  return m == null ? '' : m.group(0)!.toLowerCase();
}

bool _otherWins(List<_Token> firstTokens, String other) {
  final List<_Token> otherTokens = _tokenize(other);
  if (otherTokens.length != firstTokens.length) return false;
  var differences = 0;
  for (var i = 0; i < firstTokens.length; i++) {
    final _Token a = firstTokens[i];
    final _Token b = otherTokens[i];
    if (a.raw == b.raw) continue;
    final String aWord = _core(a.raw);
    final String bWord = _core(b.raw);
    if (aWord == bWord) return false;
    if (RegExp(r'\d').hasMatch(a.raw) || RegExp(r'\d').hasMatch(b.raw)) {
      return false;
    }
    if (_contextSupports(firstTokens, i, aWord)) return false;
    var fits = false;
    for (final HeardRule rule in kHeardRules) {
      if (rule.heard != aWord || rule.meant != bWord) continue;
      if (_contextMatches(otherTokens, i, rule)) {
        fits = true;
        break;
      }
    }
    if (!fits) return false;
    differences++;
  }
  return differences > 0;
}

bool _contextMatches(List<_Token> tokens, int index, HeardRule rule) =>
    _sideMatches(tokens, index, 1, rule.after) ||
    _sideMatches(tokens, index, -1, rule.before);

bool _sideMatches(
  List<_Token> tokens,
  int index,
  int dir,
  List<String> contexts,
) {
  if (contexts.isEmpty) return false;
  final int near = index + dir;
  final int far = near + dir;
  // Words before the heard one need no further check; after it, "watch car
  // race" is about a race, not a car.
  bool sure(int at) =>
      contexts.any((String c) => _matches(tokens, at, c)) &&
      (dir < 0 || _farSideOk(tokens, at, contexts));
  return sure(near) || (_isSmallWord(tokens, near) && sure(far));
}

bool _contextSupports(List<_Token> tokens, int index, String word) {
  for (final HeardRule rule in kHeardRules) {
    if (rule.meant != word) continue;
    if (_contextMatches(tokens, index, rule)) return true;
  }
  return false;
}

bool _matches(List<_Token> tokens, int index, String word) =>
    index >= 0 && index < tokens.length && _core(tokens[index].raw) == word;

bool _isSmallWord(List<_Token> tokens, int index) =>
    index >= 0 &&
    index < tokens.length &&
    _smallWords.contains(_core(tokens[index].raw));

bool _farSideOk(List<_Token> tokens, int contextIndex, List<String> contexts) {
  final int next = contextIndex + 1;
  if (next >= tokens.length) return true;
  final String word = _core(tokens[next].raw);
  if (word.isEmpty) return true;
  return _allowedAfter.contains(word) || contexts.contains(word);
}

String _correctFirst(String first) {
  final List<_Token> tokens = _tokenize(first);
  final Map<int, String> replacements = <int, String>{};
  for (var i = 0; i < tokens.length; i++) {
    final String word = _core(tokens[i].raw);
    if (word.isEmpty) continue;
    for (final HeardRule rule in kHeardRules) {
      if (rule.heard != word) continue;
      if (_contextMatches(tokens, i, rule) &&
          !_contextSupports(tokens, i, word)) {
        replacements[i] = _replaceWord(tokens[i].raw, rule.meant);
        break;
      }
    }
  }
  return _rewrite(first, tokens, (int i, _Token t) => replacements[i] ?? t.raw);
}

String _rewrite(
  String text,
  List<_Token> tokens,
  String Function(int index, _Token token) change,
) {
  final StringBuffer buffer = StringBuffer();
  var cursor = 0;
  for (var i = 0; i < tokens.length; i++) {
    final _Token token = tokens[i];
    buffer.write(text.substring(cursor, token.start));
    buffer.write(change(i, token));
    cursor = token.end;
  }
  buffer.write(text.substring(cursor));
  return buffer.toString();
}

String _replaceWord(String raw, String replacement) {
  final RegExpMatch? match = RegExp(r'[A-Za-z]+').firstMatch(raw);
  if (match == null) return raw;
  final String styled = _matchStyle(match.group(0)!, replacement);
  return raw.substring(0, match.start) + styled + raw.substring(match.end);
}

String _matchStyle(String source, String replacement) {
  if (source.length > 1 && source == source.toUpperCase()) {
    return replacement.toUpperCase();
  }
  if (_isUpper(source[0])) {
    return replacement[0].toUpperCase() +
        replacement.substring(1).toLowerCase();
  }
  return replacement.toLowerCase();
}

bool _isUpper(String ch) => ch == ch.toUpperCase() && ch != ch.toLowerCase();

String _preserveCapitals(String source, String target) {
  final List<_Token> sourceTokens = _tokenize(source);
  final List<_Token> targetTokens = _tokenize(target);
  if (sourceTokens.length != targetTokens.length) return target;
  return _rewrite(target, targetTokens, (int i, _Token token) {
    return _transferCapitals(sourceTokens[i].raw, token.raw);
  });
}

String _transferCapitals(String sourceRaw, String targetRaw) {
  final RegExpMatch? sourceMatch = RegExp(r'[A-Za-z]+').firstMatch(sourceRaw);
  final RegExpMatch? targetMatch = RegExp(r'[A-Za-z]+').firstMatch(targetRaw);
  if (sourceMatch == null || targetMatch == null) return targetRaw;
  final String source = sourceMatch.group(0)!;
  final String target = targetMatch.group(0)!;
  String styled = target;
  if (source.length > 1 && source == source.toUpperCase()) {
    styled = target.toUpperCase();
  } else if (_isUpper(source[0])) {
    styled = target[0].toUpperCase() + target.substring(1).toLowerCase();
  }
  return targetRaw.substring(0, targetMatch.start) +
      styled +
      targetRaw.substring(targetMatch.end);
}
