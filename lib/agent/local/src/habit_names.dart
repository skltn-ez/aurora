/// Finds which of the user's habits a phrase means, for the built-in reader.
///
/// A name matches when it is the same words ignoring case, or when every word
/// of the name appears in the phrase, with a plural ending allowed: "coffees"
/// is "coffee", "glasses" is "glass".
library;

/// The habit name in [names] that [phrase] means, or null. An exact match is
/// preferred; otherwise the longest name whose words all appear.
String? habitNamedIn(String phrase, List<String> names) {
  final String want = phrase.trim().toLowerCase().replaceAll(
    RegExp(r'\s+'),
    ' ',
  );
  if (want.isEmpty) return null;
  for (final String name in names) {
    if (name.trim().toLowerCase() == want) return name.trim();
  }
  final List<String> words = _words(want);
  String? best;
  for (final String name in names) {
    final List<String> nameWords = _words(name);
    if (nameWords.isEmpty) continue;
    final bool all = nameWords.every(
      (String n) => words.any((String w) => habitWordMatches(w, n)),
    );
    if (all && (best == null || name.length > best.length)) best = name.trim();
  }
  return best;
}

/// The habit name in [names] that [phrase] is, not merely contains, or null.
///
/// A leading "my" or "the", a trailing "habit" and plural endings are
/// allowed. "buy coffee" is not the habit "Coffee".
String? exactHabitNamedIn(String phrase, List<String> names) {
  final List<String> want = _plainWords(phrase);
  if (want.isEmpty) return null;
  for (final String name in names) {
    final List<String> nameWords = _plainWords(name);
    if (nameWords.length != want.length) continue;
    var same = true;
    for (var i = 0; i < want.length; i++) {
      if (!habitWordMatches(want[i], nameWords[i])) {
        same = false;
        break;
      }
    }
    if (same) return name.trim();
  }
  return null;
}

List<String> _plainWords(String text) {
  final List<String> words = _words(text);
  if (words.isNotEmpty && (words.first == 'my' || words.first == 'the')) {
    words.removeAt(0);
  }
  if (words.isNotEmpty && (words.last == 'habit' || words.last == 'habits')) {
    words.removeLast();
  }
  return words;
}

List<String> _words(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((String w) => w.isNotEmpty)
    .toList();

/// True when [said] and [name] are the same word, allowing a plural ending.
bool habitWordMatches(String said, String name) =>
    said == name ||
    said == '${name}s' ||
    said == '${name}es' ||
    name == '${said}s' ||
    name == '${said}es';
