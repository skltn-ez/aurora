/// Whether a Talk message names a food that is already saved. Pure Dart, no
/// database: the caller hands in the item name and the words.
///
/// Whole tokens only, so a price question never matches Rice. A name such as
/// "Redbull, 330 ml" is matched by "red bull", "redbull" or "330 ml redbull",
/// and "Chicken momo" is matched by "momo".
library;

final RegExp _token = RegExp(r'[\p{L}\p{N}]+', unicode: true);
final RegExp _letters = RegExp(r'^\p{L}+$', unicode: true);
final RegExp _numbered = RegExp(r'^(\d+)([a-z]+)?$');

/// Units and filler words that never identify a food.
const Set<String> _filler = <String>{
  'g',
  'kg',
  'ml',
  'l',
  'cl',
  'serving',
  'servings',
  'whole',
  'pack',
  'cup',
  'cups',
  'plate',
  'glass',
  'can',
  'bottle',
  'piece',
  'pieces',
  'small',
  'large',
  'of',
  'with',
  'and',
  'the',
  'a',
};

/// Units that may follow a number inside one token, as in "330ml" or "1kg".
const Set<String> _measuring = <String>{'g', 'kg', 'mg', 'ml', 'l', 'cl'};

List<String> _tokens(String text) => <String>[
  for (final RegExpMatch m in _token.allMatches(text)) m[0]!.toLowerCase(),
];

/// A number such as "330" or "330ml", or "1kg". Only a number with a
/// measuring unit counts, so "7up" stays a food name.
bool _numberToken(String token) {
  final RegExpMatch? m = _numbered.firstMatch(token);
  if (m == null) return false;
  final String? unit = m[2];
  return unit == null || _measuring.contains(unit);
}

/// A number token such as "330", "330ml" or "1", or a unit word.
bool _fillerToken(String token) =>
    token.isEmpty || _numberToken(token) || _filler.contains(token);

/// Four letters or more: enough to name a food on its own.
bool _longWord(String token) => token.length >= 4 && _letters.hasMatch(token);

/// True when [text] mentions [itemName] as a whole word or as neighbouring
/// words joined without spaces.
bool mentionsFood(String text, String itemName) {
  final List<String> wanted = <String>[
    for (final String token in _tokens(itemName))
      if (!_fillerToken(token)) token,
  ];
  if (wanted.isEmpty) return false;
  final String whole = wanted.join();
  final List<String> said = _tokens(text);
  if (said.isEmpty) return false;
  for (var start = 0; start < said.length; start++) {
    final StringBuffer run = StringBuffer();
    for (
      var length = 1;
      length <= 4 && start + length <= said.length;
      length++
    ) {
      run.write(said[start + length - 1]);
      if (run.toString() == whole) return true;
    }
  }
  for (final String word in said) {
    if (!_longWord(word)) continue;
    for (final String name in wanted) {
      if (_longWord(name) && word == name) return true;
    }
  }
  return false;
}
