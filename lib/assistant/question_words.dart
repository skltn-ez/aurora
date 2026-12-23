/// Whether a message only asks something, and never orders a change.
///
/// A question can be answered in words by an AI service together with an
/// action. That action must never write when the user only asked, so this
/// reads the words alone: no database, no clock.
///
/// The reading is cautious: a sentence that is neither a clear question nor a
/// clear request is not a question, so nothing it came with is dropped, and a
/// sentence that is a clear question never writes.
library;

/// Words that begin a question: "what's for tomorrow", "is it late".
const Set<String> _questionStarts = {
  'what',
  "what's",
  'whats',
  'when',
  "when's",
  'whens',
  'where',
  "where's",
  'wheres',
  'which',
  'who',
  "who's",
  'whos',
  'whose',
  'why',
  'how',
  "how's",
  'hows',
  'is',
  'are',
  'am',
  'was',
  'were',
  'do',
  'does',
  'did',
  'has',
  'any',
  'anything',
};

/// Two words that begin a question together: "have I got a call today".
const List<String> _haveI = ['have', 'i'];

/// Words that begin a request, even when the sentence ends with "?":
/// "can you move gym to 5?" is still a thing to do.
const Set<String> _requestStarts = {
  'can',
  'could',
  'will',
  'would',
  'please',
  "let's",
  'lets',
};

/// Words that begin an order: "add milk", "move gym to 5".
const Set<String> _orderStarts = {
  'add',
  'remind',
  'move',
  'change',
  'delete',
  'remove',
  'cancel',
  'mark',
  'finish',
  'log',
  'set',
  'rename',
  'reschedule',
  'remember',
  'forget',
  'undo',
  'schedule',
  'put',
  'make',
  'create',
  'note',
};

/// Requests of several words: "how about adding milk".
const List<List<String>> _requestPhrases = [
  ['why', "don't", 'you'],
  ['why', 'dont', 'you'],
  ['how', 'about'],
  ['what', 'about'],
];

/// Words that may come before the question or order word.
const Set<String> _leads = {'hey', 'ok', 'so', 'and', 'aurora'};

/// Words after which an order may follow a question in one sentence:
/// "what's tomorrow and move gym to 5".
const Set<String> _joins = {'and', 'then'};

/// One word of a sentence, and what came just before it.
final class _Word {
  const _Word(this.text, {required this.afterJoin, required this.afterComma});

  final String text;

  /// The word before it was "and" or "then".
  final bool afterJoin;

  /// A comma came between it and the word before it.
  final bool afterComma;
}

/// True only when every sentence in [text] is a question.
///
/// Sentences end at ".", "!" or "?", or at a line break. Empty sentences are
/// ignored. A request is never a question, even with "?", and neither is a
/// question followed by an order in the same sentence.
bool isOnlyQuestion(String text) {
  var sawOne = false;
  for (final sentence in _sentences(text)) {
    final words = _tokenize(sentence);
    if (words.isEmpty) continue;
    if (!_isQuestion(sentence, words)) return false;
    sawOne = true;
  }
  return sawOne;
}

/// The parts of [text] that hold any letter or digit, each with its own end
/// mark kept, so a sentence ending in "?" can be told apart.
Iterable<String> _sentences(String text) sync* {
  final buffer = StringBuffer();
  for (final char in text.split('')) {
    if (char == '\n') {
      final sentence = buffer.toString().trimRight();
      buffer.clear();
      if (_tokenize(sentence).isNotEmpty) yield sentence;
      continue;
    }
    buffer.write(char);
    if (char == '.' || char == '!' || char == '?') {
      final sentence = buffer.toString().trimRight();
      buffer.clear();
      if (_tokenize(sentence).isNotEmpty) yield sentence;
    }
  }
  final rest = buffer.toString().trimRight();
  if (_tokenize(rest).isNotEmpty) yield rest;
}

bool _isQuestion(String sentence, List<_Word> words) {
  // A request is never a question, even with a question mark.
  if (_startsRequest(_afterLeads(words))) return false;
  // "what's tomorrow, add milk" asks and then orders: not only a question.
  if (_hasLateOrder(words)) return false;
  if (sentence.trimRight().endsWith('?')) return true;
  return _startsQuestion(_afterLeads(words));
}

/// The words of [sentence], lower-cased with a straight apostrophe, each
/// noting a comma or an "and"/"then" in the gap before it.
List<_Word> _tokenize(String sentence) {
  final words = <_Word>[];
  final text = sentence.toLowerCase().replaceAll('’', "'");
  var last = 0;
  for (final match in RegExp(r"[a-z0-9']+").allMatches(text)) {
    final gap = text.substring(last, match.start);
    last = match.end;
    final prev = words.isEmpty ? null : words.last.text;
    words.add(
      _Word(
        match.group(0)!,
        afterJoin: prev != null && _joins.contains(prev),
        afterComma: prev != null && gap.contains(','),
      ),
    );
  }
  return words;
}

/// [words] without the words that may come first.
List<_Word> _afterLeads(List<_Word> words) {
  var i = 0;
  while (i < words.length && _leads.contains(words[i].text)) {
    i++;
  }
  return i == 0 ? words : words.sublist(i);
}

bool _startsQuestion(List<_Word> words) {
  if (words.isEmpty) return false;
  if (_questionStarts.contains(words.first.text)) return true;
  return _matchesAt(words, 0, _haveI);
}

bool _startsRequest(List<_Word> words) {
  if (words.isEmpty) return false;
  final first = words.first.text;
  if (_requestStarts.contains(first) || _orderStarts.contains(first)) {
    return true;
  }
  for (final phrase in _requestPhrases) {
    if (_matchesAt(words, 0, phrase)) return true;
  }
  return false;
}

/// True when an order follows the question part of the sentence, after "and",
/// "then" or a comma: "is it late, add milk".
bool _hasLateOrder(List<_Word> words) {
  for (var i = 1; i < words.length; i++) {
    if (!_orderStarts.contains(words[i].text)) continue;
    if (words[i].afterJoin || words[i].afterComma) return true;
  }
  return false;
}

bool _matchesAt(List<_Word> words, int at, List<String> phrase) {
  if (words.length < at + phrase.length) return false;
  for (var i = 0; i < phrase.length; i++) {
    if (words[at + i].text != phrase[i]) return false;
  }
  return true;
}
