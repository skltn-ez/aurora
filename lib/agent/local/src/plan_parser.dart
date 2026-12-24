/// A request to plan a day that does not say what to plan. It is a question,
/// never a task called "Plan something".
library;

import 'models.dart';

const String planSuggestion =
    'What would you like to plan? For example "gym at 6 pm" or '
    '"call Sam at 3 pm".';

const Set<String> _filler = <String>{
  'a',
  'an',
  'the',
  'my',
  'our',
  'something',
  'everything',
  'out',
  'day',
  'morning',
  'afternoon',
  'evening',
  'night',
  'today',
  'tomorrow',
  'tonight',
  'week',
  'weekend',
  'for',
  'on',
  'in',
  'at',
  'this',
  'next',
};

final RegExp _planStart = RegExp(
  r'^(?:(?:can|could|would|will)\s+you\s+)?(?:help\s+me\s+)?'
  r'(?:(?:make|create|draft|prepare)\s+(?:me\s+)?(?:a|an|the|my)\s+plan'
  r'|plan)\b(.*)$',
  caseSensitive: false,
);

final RegExp _logMeal = RegExp(
  r'^log\s+(?:your|my|a|the)?\s*(breakfast|lunch|dinner|meal|snack)$',
  caseSensitive: false,
);

/// "log my lunch" with nothing eaten named: ask what it was. It is neither a
/// habit nor a task.
LocalAgentResult? parseMealRequest(String text) {
  final RegExpMatch? match = _logMeal.firstMatch(
    text.trim().replaceFirst(RegExp(r'[.!]+$'), ''),
  );
  if (match == null) return null;
  final String meal = match.group(1)!.toLowerCase();
  return NotUnderstood(
    asks: true,
    suggestion:
        'What did you have? For example "I had rice and dal'
        '${meal == 'meal' || meal == 'snack' ? '' : ' for $meal'}".',
  );
}

/// "plan something for today", "plan my day", "make a plan for tomorrow":
/// nothing was named, so ask what to plan. A request that names its own thing
/// ("plan the trip to the lake tomorrow") is left for the task parser.
LocalAgentResult? parsePlanRequest(String text) {
  final String clean = text
      .trim()
      .replaceFirst(RegExp(r'[.!]+$'), '')
      .toLowerCase();
  final RegExpMatch? match = _planStart.firstMatch(clean);
  if (match == null) return null;
  final String rest = (match.group(1) ?? '').trim();
  if (rest.isEmpty) {
    return const NotUnderstood(asks: true, suggestion: planSuggestion);
  }
  final List<String> words = rest
      .split(RegExp(r'\s+'))
      .where((String word) => word.isNotEmpty)
      .toList();
  if (words.every(_filler.contains)) {
    return const NotUnderstood(asks: true, suggestion: planSuggestion);
  }
  return null;
}
