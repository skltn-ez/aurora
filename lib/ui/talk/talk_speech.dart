/// What Aurora says when it reads an answer or a card aloud.
///
/// Pure functions, so the rules can be tested without a screen or a voice.
/// Answers keep their words but lose markdown, links and emoji. Cards become
/// one short sentence. Times and units are spelled the way a voice says them.
library;

import '../../assistant/assistant.dart';

/// Longest reply Aurora reads in one go, in characters.
const int kMaxSpokenChars = 300;

/// A plain answer, ready to be spoken. Empty when nothing is left to say.
String speakableText(String raw) {
  final String plain = _plainSpeech(_stripMarkup(raw));
  return capSpeech(plain);
}

/// One short sentence for a card. Question cards are read as the question.
String speakableCard(CardEntry card) {
  final String label = _plainSpeech(_stripMarkup(card.label)).trim();
  final String title = _plainSpeech(_stripMarkup(card.title)).trim();
  final String detail = _plainSpeech(_detailPhrase(card.detail));

  if (card.state == CardState.asking) {
    final String question = label.isEmpty
        ? 'Should I add this?'
        : _asQuestion(label);
    final String about = <String>[
      title,
      detail,
    ].where((String s) => s.isNotEmpty).join(', ');
    if (about.isEmpty) return capSpeech(question);
    return capSpeech('$question $about.');
  }

  if (card.kind == CardKind.meal && card.state == CardState.added) {
    final String? meal = _mealSentence(detail);
    if (meal != null) return capSpeech(meal);
  }

  final String body = <String>[
    label,
    title,
    detail,
  ].where((String s) => s.isNotEmpty).join(', ');
  return capSpeech(_asSentence(body));
}

/// Cuts [text] at a sentence end near [max], or at a word boundary when the
/// text has no sentence end before it.
String capSpeech(String text, {int max = kMaxSpokenChars}) {
  final String trimmed = text.trim();
  if (trimmed.length <= max) return trimmed;
  final String head = trimmed.substring(0, max);
  final RegExpMatch? end = RegExp(r'[.!?](?=\s|$)').allMatches(head).lastOrNull;
  if (end != null && end.end > 0) return head.substring(0, end.end).trim();
  final int space = head.lastIndexOf(' ');
  return (space > 0 ? head.substring(0, space) : head).trim();
}

String _asSentence(String body) {
  if (body.isEmpty) return '';
  final String last = body[body.length - 1];
  if (last == '.' || last == '!' || last == '?') return body;
  return '$body.';
}

String _asQuestion(String label) {
  final String last = label[label.length - 1];
  if (last == '.' || last == '!' || last == '?') return label;
  return '$label?';
}

String? _mealSentence(String detail) {
  final RegExpMatch? calories = RegExp(
    r'(\d[\d,.]*)\s*(?:kcal|calories)',
    caseSensitive: false,
  ).firstMatch(detail);
  final List<String> parts = detail.split(',');
  final String last = parts.isEmpty ? '' : parts.last.trim().toLowerCase();
  const Set<String> meals = <String>{'breakfast', 'lunch', 'dinner', 'snack'};
  if (calories == null || !meals.contains(last)) return null;
  final String kcal = calories.group(1)!;
  return 'Added $last, $kcal calories.';
}

String _detailPhrase(String raw) {
  var out = raw.trim();
  out = out.replaceFirst(RegExp(r'^Today\b', caseSensitive: false), 'today');
  out = out.replaceFirst(
    RegExp(r'^Tomorrow\b', caseSensitive: false),
    'tomorrow',
  );
  out = out.replaceAllMapped(
    RegExp(
      r',\s*(?=\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\.?)',
      caseSensitive: false,
    ),
    (_) => ' at ',
  );
  return out;
}

String _stripMarkup(String raw) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  // Images and links become their words, or nothing for bare addresses.
  text = text.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\([^)]*\)'),
    (Match m) => m.group(1) ?? '',
  );
  text = text.replaceAll(RegExp(r'<https?://[^>]+>', caseSensitive: false), '');
  text = text.replaceAll(RegExp(r'https?://\S+', caseSensitive: false), '');
  text = text.replaceAll(RegExp(r'</?[A-Za-z][^>]*>'), '');
  // Markdown signs at the start of a line.
  text = text.replaceAll(
    RegExp(r'^[ \t]{0,3}#{1,6}[ \t]+', multiLine: true),
    '',
  );
  text = text.replaceAll(RegExp(r'^[ \t]{0,3}>[ \t]?', multiLine: true), '');
  text = text.replaceAll(
    RegExp(r'^[ \t]{0,3}(?:[-*+•◦▪▫‣⁃]|\d{1,3}[.)])[ \t]+', multiLine: true),
    '',
  );
  // Rules and lines made only of symbols say nothing.
  text = text
      .split('\n')
      .where((String line) {
        final String bare = line.trim();
        if (bare.isEmpty) return false;
        if (RegExp(r'^[-*_=~]{3,}$').hasMatch(bare)) return false;
        return RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(bare);
      })
      .join(' ');
  // Paired emphasis and code markers, then any stray ones.
  text = text.replaceAllMapped(
    RegExp(r'(\*\*|__)(.*?)\1', dotAll: true),
    (Match m) => m.group(2) ?? '',
  );
  text = text.replaceAllMapped(
    RegExp(r'~~(.*?)~~', dotAll: true),
    (Match m) => m.group(1) ?? '',
  );
  text = text.replaceAllMapped(
    RegExp(r'(\*|_)([^*_\n]+)\1'),
    (Match m) => m.group(2) ?? '',
  );
  text = text.replaceAll(RegExp(r'[`*_~]+'), '');
  // Emoji and their joiners.
  text = text.replaceAll(
    RegExp(
      r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{1F1E6}-\u{1F1FF}\u{FE0F}\u{200D}\u{2190}-\u{21FF}]',
      unicode: true,
    ),
    '',
  );
  text = text.replaceAll(RegExp(r'\s+'), ' ');
  return text.trim();
}

String _plainSpeech(String text) {
  var out = text;
  out = out.replaceAllMapped(
    RegExp(r'\b(\d{1,2}):00[ \t]*([ap])\.?[ \t]?m\.?', caseSensitive: false),
    (Match m) => '${m.group(1)} ${m.group(2)!.toLowerCase()}m',
  );
  out = out.replaceAllMapped(
    RegExp(r'\b(\d{1,2}:\d{2})[ \t]*([ap])\.?[ \t]?m\.?', caseSensitive: false),
    (Match m) => '${m.group(1)} ${m.group(2)!.toLowerCase()}m',
  );
  out = out.replaceAllMapped(
    RegExp(r'(\d[\d,.]*)[ \t]*kcal\b', caseSensitive: false),
    (Match m) => '${m.group(1)} calories',
  );
  out = _unitPattern(out, r'g', 'gram', 'grams');
  out = _unitPattern(out, r'(?:mins?|minutes?)', 'minute', 'minutes');
  out = _unitPattern(out, r'(?:hrs?|hours?)', 'hour', 'hours');
  out = _unitPattern(out, r'h', 'hour', 'hours');
  out = _unitPattern(out, r's', 'second', 'seconds');
  return out.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

String _unitPattern(String text, String unit, String singular, String plural) {
  return text.replaceAllMapped(
    RegExp('(?<![\\w.])(\\d[\\d,.]*)[ \\t]*$unit\\b', caseSensitive: false),
    (Match m) {
      final String number = m.group(1)!;
      final String word = number.replaceAll(',', '') == '1' ? singular : plural;
      return '$number $word';
    },
  );
}
