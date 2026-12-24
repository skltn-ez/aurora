/// Finds the one saved item whose title sounds like the words the user said.
///
/// This is a pure comparison: it never changes anything and is only asked
/// after an ordinary name match failed. Words of three letters or fewer must
/// be equal; longer words may differ within an edit distance that grows with
/// their length or share a sound key.
library;

/// One saved item that could be meant. [open] items are preferred, and a
/// newer [createdAtUtc] breaks a tie.
final class SoundCandidate {
  const SoundCandidate({
    required this.title,
    this.createdAtUtc = '',
    this.open = true,
  });

  final String title;
  final String createdAtUtc;
  final bool open;
}

/// The title of the one candidate that sounds like [words], or null when
/// none does or two are about equally close.
String? soundAlike(String words, Iterable<SoundCandidate> candidates) {
  final wanted = _tokens(words);
  if (wanted.isEmpty) return null;

  final scored = <({SoundCandidate item, int score})>[];
  for (final candidate in candidates) {
    final have = _tokens(candidate.title);
    if (have.isEmpty) continue;
    var total = 0;
    var ok = true;
    for (final word in wanted) {
      int? best;
      for (final other in have) {
        final score = _wordScore(word, other);
        if (score == null) continue;
        if (best == null || score < best) best = score;
      }
      if (best == null) {
        ok = false;
        break;
      }
      total += best;
    }
    if (ok) scored.add((item: candidate, score: total));
  }
  if (scored.isEmpty) return null;

  var bestScore = scored.first.score;
  for (final entry in scored) {
    if (entry.score < bestScore) bestScore = entry.score;
  }
  var top = [
    for (final entry in scored)
      if (entry.score == bestScore) entry,
  ];

  // Prefer items that are still open.
  if (top.any((entry) => entry.item.open)) {
    top = [
      for (final entry in top)
        if (entry.item.open) entry,
    ];
  }
  // One distinct title is a clear answer.
  final titles = {for (final entry in top) entry.item.title};
  if (titles.length == 1) return titles.single;

  // Among equally close titles, the newest one wins only when it is clearly
  // newer than the rest. Otherwise the choice is too uncertain to suggest.
  final newest = top.reduce(
    (a, b) => a.item.createdAtUtc.compareTo(b.item.createdAtUtc) >= 0 ? a : b,
  );
  if (newest.item.createdAtUtc.isEmpty) return null;
  var strictlyNewer = true;
  for (final entry in top) {
    if (identical(entry.item, newest.item)) continue;
    if (entry.item.createdAtUtc == newest.item.createdAtUtc) {
      strictlyNewer = false;
      break;
    }
  }
  return strictlyNewer ? newest.item.title : null;
}

const _stopWords = {
  'the',
  'my',
  'a',
  'an',
  'to',
  'task',
  'remind',
  'me',
  'that',
  'it',
  'on',
  'at',
  'for',
  'of',
  'and',
  'please',
  'reminder',
  'this',
  'is',
  'with',
};

List<String> _tokens(String text) => [
  for (final part in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
    if (part.isNotEmpty && !_stopWords.contains(part)) part,
];

/// Lower is closer. Null means the two words do not sound alike.
int? _wordScore(String a, String b) {
  if (a == b) return 0;
  // Words of three letters or fewer must be equal.
  if (a.length <= 3 || b.length <= 3) return null;
  if (a[0] != b[0]) return null;
  if (_soundKey(a) == _soundKey(b)) return 1;
  final limit = _limit(a.length > b.length ? a.length : b.length);
  final distance = _editDistance(a, b);
  if (distance <= limit) return 1 + distance;
  return null;
}

/// The most letters two words may differ by at their length.
int _limit(int length) => (length / 3).floor().clamp(1, 4);

/// A soundex-like key: the first letter plus up to three neighbouring
/// consonant groups, so spelling differences that sound the same agree.
String _soundKey(String word) {
  const Map<String, String> codes = {
    'b': '1',
    'f': '1',
    'p': '1',
    'v': '1',
    'c': '2',
    'g': '2',
    'j': '2',
    'k': '2',
    'q': '2',
    's': '2',
    'x': '2',
    'z': '2',
    'd': '3',
    't': '3',
    'l': '4',
    'm': '5',
    'n': '5',
    'r': '6',
  };
  final letters = word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (letters.isEmpty) return '';
  final out = <String>[letters[0]];
  var last = codes[letters[0]] ?? '';
  for (var i = 1; i < letters.length && out.length < 4; i++) {
    final ch = letters[i];
    final code = codes[ch] ?? '';
    if (code.isEmpty) {
      if (ch != 'h' && ch != 'w') last = '';
      continue;
    }
    if (code != last) out.add(code);
    last = code;
  }
  return out.join();
}

int _editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0);
    current[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var best = previous[j] + 1;
      if (current[j - 1] + 1 < best) best = current[j - 1] + 1;
      if (previous[j - 1] + cost < best) best = previous[j - 1] + cost;
      current[j] = best;
    }
    previous = current;
  }
  return previous[b.length];
}
