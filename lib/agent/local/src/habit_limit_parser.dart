/// Built-in reading of a habit's limit and note: "limit coffee to 2 cups a
/// day", "add a note to coffee: ...", "remove the note from coffee", and a new
/// habit with "at most" or a note.
///
/// Only the sentence shapes below are read. Money and food sentences, and a
/// note sentence about a habit the user does not have, stay as they were.
library;

import 'habit_names.dart';
import 'habit_parser.dart';
import 'models.dart';
import 'text_utils.dart';

/// Count words a limit may be in: "2 cups", "3 times", "1 glass".
const String _countUnits =
    r'cups?|glass(?:es)?|times?|pieces?|servings?|drinks?|cigarettes?|'
    r'biscuits?|sweets?|coffees?|snacks?|pages?|steps?|hours?|minutes?|'
    r'pints?|km|litres?|liters?';

/// Words that make a sentence about money, not a habit.
final RegExp _moneyish = RegExp(
  r'\b(?:budget|spend|spends|spent|spending|money|cost|costs|paid|pay|price|'
  r'rs|rupees?|dollars?|bills?|income|month|monthly|year|yearly|'
  r'calories?|kcal|protein|carbs?|food|meals?)\b',
  caseSensitive: false,
);

final RegExp _limitSentence = RegExp(
  '^(?:please\\s+)?limit\\s+(?:my\\s+|the\\s+)?(.+?)\\s+to\\s+(\\d{1,4})'
  '\\s*(?:($_countUnits)\\b)?'
  '(?:\\s+(?:a|per|each)\\s+day|\\s+daily)?\\s*\\.?\$',
  caseSensitive: false,
);

final RegExp _addHabitStart = RegExp(
  r'^(?:please\s+)?(?:add|create|start|make|track|set\s+up)\s+'
  r'(?:(?:a|an|the|new|my)\s+)*(?:habits?|routines?)\b',
  caseSensitive: false,
);

final RegExp _limitPhrase = RegExp(
  r'\b(?:at\s+most|no\s+more\s+than|max(?:imum)?|limit\s+to)\s+(?=\d)',
  caseSensitive: false,
);

final RegExp _limitDay = RegExp(
  r'\b(?:(?:a|per|each)\s+day|daily)\b',
  caseSensitive: false,
);

final RegExp _noteTail = RegExp(
  r'[,;.]?\s*\bnote\s*:\s*(.+)$',
  caseSensitive: false,
);

final RegExp _addNote = RegExp(
  r'^(?:add|set|write|put)\s+(?:a\s+|an\s+|the\s+)?note\s+(?:to|for|on|of)\s+'
  r'(.+?)\s*:\s*(.+)$',
  caseSensitive: false,
);

final RegExp _setNote = RegExp(
  r'^(?:set|change|update|edit)\s+(?:the\s+|a\s+)?note\s+(?:of|for|on)\s+'
  r'(.+?)\s*(?::|\bto\b)\s*(.+)$',
  caseSensitive: false,
);

final RegExp _removeNote = RegExp(
  r'^(?:remove|delete|clear|drop)\s+(?:the\s+|my\s+|a\s+)?note\s+'
  r'(?:from|of|on)\s+(.+)$',
  caseSensitive: false,
);

/// A limit, note or new-habit-with-limit sentence, or null when the sentence
/// is not one of these. [context] supplies the habits the user already has.
LocalAgentResult? parseHabitLimit(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return _noteChange(trimmed, context) ??
      _limitChange(trimmed, context) ??
      _addWithLimit(trimmed, now, context);
}

/// "add a note to coffee: ...", "set the note of coffee to ...", "remove the
/// note from coffee". Only for a habit the user already has.
LocalAgentResult? _noteChange(String text, LocalAgentContext context) {
  final RegExpMatch? add = _addNote.firstMatch(text);
  final RegExpMatch? set = add == null ? _setNote.firstMatch(text) : null;
  final RegExpMatch? match = add ?? set;
  if (match != null) {
    final String? habit = exactHabitNamedIn(
      match.group(1)!,
      context.habitNames,
    );
    final String note = match.group(2)!.trim();
    if (habit == null || note.isEmpty) return null;
    return ChangeHabit(habit: habit, note: note);
  }
  final RegExpMatch? removed = _removeNote.firstMatch(text);
  if (removed == null) return null;
  final String? habit = exactHabitNamedIn(
    removed.group(1)!,
    context.habitNames,
  );
  if (habit == null) return null;
  return ChangeHabit(habit: habit, clearNote: true);
}

/// "limit coffee to 2 cups a day". An existing habit is changed to a limit;
/// a new one is made as a limit habit. Without a count word the sentence
/// needs a habit the user has, so "limit groceries to 200 a month" is not read.
LocalAgentResult? _limitChange(String text, LocalAgentContext context) {
  final RegExpMatch? match = _limitSentence.firstMatch(text);
  if (match == null) return null;
  final String said = match.group(1)!.trim();
  final int goal = int.parse(match.group(2)!);
  final String? unit = match.group(3)?.toLowerCase();
  if (goal <= 0 || _moneyish.hasMatch(said) || _moneyish.hasMatch(text)) {
    return null;
  }
  final String? habit = exactHabitNamedIn(said, context.habitNames);
  if (unit == null && habit == null) return null;
  if (habit != null) {
    return ChangeHabit(
      habit: habit,
      goal: goal.toDouble(),
      atMostChange: 'at_most',
    );
  }
  return AddHabit(
    name: capitalizeFirst(said),
    kind: HabitKind.count,
    goal: goal.toDouble(),
    unit: unit!,
    atMost: true,
  );
}

/// "add a habit coffee, at most 2 cups a day", "add habit coffee max 2 cups,
/// note: cut my caffeine": the habit is read as usual, then the limit and the
/// note are taken off and kept.
LocalAgentResult? _addWithLimit(
  String text,
  DateTime now,
  LocalAgentContext context,
) {
  final bool hasLimit = _limitPhrase.hasMatch(text);
  if (!_addHabitStart.hasMatch(text) ||
      (!hasLimit && !_noteTail.hasMatch(text))) {
    return null;
  }
  String rest = text;
  String note = '';
  final RegExpMatch? tail = _noteTail.firstMatch(rest);
  if (tail != null) {
    note = tail.group(1)!.trim();
    rest = rest.substring(0, tail.start).trim();
  }
  if (hasLimit) {
    rest = rest
        .replaceAll(_limitPhrase, '')
        .replaceAll(_limitDay, '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }
  final LocalAgentResult? created = parseHabitCreate(rest, now, context);
  if (created is! AddHabit) return null;
  return AddHabit(
    name: created.name,
    kind: created.kind,
    goal: created.goal,
    unit: created.unit,
    repeat: created.repeat,
    time: created.time,
    everyMinutes: created.everyMinutes,
    untilMinutes: created.untilMinutes,
    note: note,
    atMost: hasLimit,
    spans: created.spans,
  );
}
