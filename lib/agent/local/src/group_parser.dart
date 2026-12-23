/// Task group (category) commands: making a group, and moving a task into one.
///
/// Only self-contained phrasings are read. When the group words are there but
/// the task or the name is not, the result asks for it instead of saving
/// anything, so such a request never becomes a new task.
library;

import 'models.dart';
import 'text_utils.dart';

/// The longest group name the group sheet takes.
const int groupNameMaxLength = 20;

/// A polite opener, which belongs to the ask and not to the words.
final RegExp _opener = RegExp(
  r'^\s*(?:(?:please|hey|hi|hello|ok(?:ay)?|aurora|so|um)[,\s!]+)*',
  caseSensitive: false,
);

final RegExp _trailer = RegExp(r'[\s.!?]+$');

/// "category", "categories", "group", "groups". A list is not a category.
const String _noun = r'(?:categor(?:y|ies)|groups?)';

/// A create command with no name at all, as the whole last sentence.
///
/// It counts only at the start of the message or right after a sentence end,
/// and after an optional joining word, so "Remind me to create a group" stays
/// a reminder.
final RegExp _createTail = RegExp(
  r'(?:^|[.!?]\s*)(?:(?:and|also|please|then)\s*,?\s*)*'
  r'(?:create|make|add|start|set\s+up)\s+'
  r'(?:a|an|the)\s+(?:new\s+)?'
  '$_noun'
  r'\s*[.!?]*$',
  caseSensitive: false,
);

/// "create a category", "make a new group", "add a group".
///
/// The article, the word "new", the noun and a "called"/"named" connector are
/// each remembered: they decide whether what follows can be a name at all.
final RegExp _createPattern = RegExp(
  r'^(?:create|make|add|start|set\s+up|new)\s+'
  r'(?:(a|an|the)\s+)?'
  r'(?:(new)\s+)?'
  '$_noun'
  r'\s*'
  r'(?:(called|named|with\s+the\s+name(?:\s+of)?|name\s+is)\s+)?'
  r'(.*)$',
  caseSensitive: false,
);

/// "put wash scooter in the Home category", "add wash scooter to category
/// Home": the verb, the task and the group name.
final RegExp _movePattern = RegExp(
  r'^(?:put|move|add|set|change|file|organise|organize)\s+'
  r'(?:the\s+|my\s+)?(.+?)\s+'
  r'(?:in|to|into|under|inside)\s+(?:(a|an|the)\s+)?'
  '$_noun'
  r'\s+'
  r'(?:(called|named|name|the\s+name)\s+)?(.+)$',
  caseSensitive: false,
);

/// "move wash scooter to the Home category": the name comes before the noun.
final RegExp _moveToNamedPattern = RegExp(
  r'^(?:put|move|add|set|change|file|organise|organize)\s+'
  r'(?:the\s+|my\s+)?(.+?)\s+'
  r'(?:in|to|into|under|inside)\s+(?:(a|an|the)\s+)?(.+?)\s+'
  '$_noun'
  r'$',
  caseSensitive: false,
);

/// "put wash scooter in Home": no group word, so only a known group counts.
final RegExp _moveBarePattern = RegExp(
  r'^(?:put|move|file)\s+(?:the\s+|my\s+)?(.+?)\s+'
  r'(?:in|to|into|under|inside)\s+(?:the\s+|my\s+)?([^,]+)$',
  caseSensitive: false,
);

/// "it in Home", "that should go under category Home": the thing to move is
/// not named, so the group words alone cannot save anything.
final RegExp _pronounPrefix = RegExp(
  r'^(?:it|that|this|them)\s+'
  r'(?:(?:goes|should\s+go|should\s+be|belongs)\s+)?'
  r'(?:in|into|to|under)\s+'
  r'(?:the\s+|a\s+|an\s+)?'
  r'(.*)$',
  caseSensitive: false,
);

/// Words that name no task of their own ("put it in Home").
const Set<String> _vague = <String>{
  'it',
  'that',
  'this',
  'them',
  'those',
  'these',
  'something',
  'anything',
};

/// A group command in [text], or null when the text is not one.
///
/// [context] carries the group names the user already has, so "put X in Home"
/// counts only when Home is one of them.
LocalAgentResult? parseGroupCommand(String text, LocalAgentContext context) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) return null;

  // "Create an category" as the last thing said asks for the name, whatever
  // came before it. Nothing is saved.
  if (_createTail.hasMatch(trimmed)) return _askName();

  final String body = collapseWhitespace(
    trimmed.replaceFirst(_opener, '').replaceAll(_trailer, ''),
  );
  if (body.isEmpty) return null;

  // "it under category name home", "that should go in Study": the thing to
  // move is not named, so ask which task instead of saving anything.
  final LocalAgentResult? pronoun = _pronoun(body, context);
  if (pronoun != null) return pronoun;

  final LocalAgentResult? create = _create(body);
  if (create != null) return create;

  return _move(body, context);
}

/// A sentence whose object is "it", "that" or "this" rather than a task.
LocalAgentResult? _pronoun(String body, LocalAgentContext context) {
  final RegExpMatch? m = _pronounPrefix.firstMatch(body);
  if (m == null) return null;
  final String rest = _clean(m.group(1) ?? '');
  if (rest.isEmpty) return null;

  final RegExpMatch? noun = RegExp(
    '^$_noun\\b\\s*(?:(?:called|named|name|the\\s+name)\\s+)?(.*)\$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (noun != null) {
    final String name = _clean(noun.group(1) ?? '');
    return _askTask(name.isEmpty ? null : _capital(name));
  }
  // Without a category word only an existing group counts.
  final String? known = _knownGroupIn(rest, context);
  return known == null ? null : _askTask(_capital(known));
}

/// "Create a category called Home", "make a new group Home".
LocalAgentResult? _create(String body) {
  final RegExpMatch? m = _createPattern.firstMatch(body);
  if (m == null) return null;
  final bool saidNew = m.group(2) != null;
  final String? connector = m.group(3);
  final String rest = _clean(m.group(4) ?? '');
  if (rest.isEmpty) return _askName();
  if (connector == null) {
    // Without "called" or "named", only one word can be a name, and only when
    // "new" was said or the word is a name: a capital.
    final List<String> words = rest.split(' ');
    if (words.length != 1) return null;
    final String word = words.single;
    final bool capital = word[0] != word[0].toLowerCase();
    if (!saidNew && !capital) return null;
  }
  if (rest.length > groupNameMaxLength || rest.split(' ').length > 3) {
    return null;
  }
  return CreateGroup(name: _capital(rest));
}

/// "put wash scooter in Home", "move wash scooter to the Home category".
LocalAgentResult? _move(String body, LocalAgentContext context) {
  final RegExpMatch? nounNamed = _movePattern.firstMatch(body);
  if (nounNamed != null) {
    return _moving(
      _clean(nounNamed.group(1) ?? ''),
      _clean(nounNamed.group(4) ?? ''),
      article: nounNamed.group(2),
      connector: nounNamed.group(3),
      context: context,
    );
  }
  final RegExpMatch? namedFirst = _moveToNamedPattern.firstMatch(body);
  if (namedFirst != null) {
    return _moving(
      _clean(namedFirst.group(1) ?? ''),
      _clean(namedFirst.group(3) ?? ''),
      article: namedFirst.group(2),
      connector: null,
      context: context,
    );
  }
  // Without a group word only an existing group counts.
  final RegExpMatch? bare = _moveBarePattern.firstMatch(body);
  if (bare == null) return null;
  final String words = _clean(bare.group(1) ?? '');
  final String tail = bare.group(2)!.trim();
  // "put it in Home" names no task: ask which one, without needing the group.
  if (_vague.contains(words.toLowerCase())) {
    final String? known = _knownGroupIn(tail, context);
    return _askTask(_capital(known ?? _clean(tail)));
  }
  final String? known = _knownGroupIn(tail, context);
  if (known == null) return null;
  return _moveResult(words, known);
}

/// [words] into the category [name] read beside the noun, or null when the
/// words are not a group command at all.
LocalAgentResult? _moving(
  String words,
  String name, {
  required String? article,
  required String? connector,
  required LocalAgentContext context,
}) {
  final String clean = name.trim();
  // Without "called" or "named", a bare word after the noun is often just
  // more of the sentence: "add photos to the group chat tomorrow". Only a
  // known category, or a name word, is taken as the category.
  if (connector == null && _knownGroupIn(clean, context) == null) {
    if (!_isNameWord(clean, article: article != null)) return null;
  }
  return _moveResult(words, clean);
}

/// True when [name] can be a category name said without "called".
///
/// A name is one word that starts with a capital, or any name when the
/// article was left out ("in Study").
bool _isNameWord(String name, {required bool article}) {
  if (name.isEmpty) return false;
  final List<String> words = name.split(' ');
  if (words.length > 3) return false;
  if (!article) return true;
  if (words.length != 1) return false;
  final String word = words.single;
  return word[0] != word[0].toLowerCase();
}

/// The answer for moving [words] into [name], or a question when either is
/// missing or too long to be one.
LocalAgentResult? _moveResult(String words, String name) {
  final String task = words.trim();
  if (task.isEmpty || _vague.contains(task.toLowerCase())) {
    return _askTask(name.isEmpty ? null : _capital(name));
  }
  if (task.length > 60 || task.split(' ').length > 8) {
    return _askTask(name.isEmpty ? null : _capital(name));
  }
  if (name.isEmpty) return _askName();
  if (name.length > groupNameMaxLength || name.split(' ').length > 3) {
    return _askName();
  }
  return ChangeTask(words: _capital(task), group: _capital(name));
}

NotUnderstood _askTask(String? name) => NotUnderstood(
  asks: true,
  suggestion: name == null || name.isEmpty
      ? 'Which task should go in that category?'
      : 'Which task should go in $name?',
);

NotUnderstood _askName() => const NotUnderstood(
  asks: true,
  suggestion: 'What should the category be called?',
);

/// [text] without a leading article or possessive and without a full stop.
String _clean(String text) {
  String out = collapseWhitespace(text).replaceAll(_trailer, '').trim();
  out = out.replaceFirst(
    RegExp(r'^(?:the|a|an|my|our)\s+', caseSensitive: false),
    '',
  );
  return out.replaceAll(_trailer, '').trim();
}

/// [name] with its first letter as a capital, as the group sheet writes it.
String _capital(String name) {
  if (name.isEmpty) return name;
  return name[0].toUpperCase() + name.substring(1);
}

/// The known group named in [text], or null.
String? _knownGroupIn(String text, LocalAgentContext context) {
  final String haystack = text.toLowerCase();
  for (final name in context.groupNames) {
    final clean = name.trim();
    if (clean.isEmpty) continue;
    final needle = clean.toLowerCase();
    final at = haystack.lastIndexOf(needle);
    if (at < 0) continue;
    final before = at == 0 ? ' ' : haystack[at - 1];
    final after = at + needle.length >= haystack.length
        ? ' '
        : haystack[at + needle.length];
    if (_isWordEdge(before) && _isWordEdge(after)) return clean;
  }
  return null;
}

bool _isWordEdge(String c) => !RegExp(r'[a-z0-9_]').hasMatch(c);
