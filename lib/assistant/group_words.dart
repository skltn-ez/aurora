/// Finds a task group named in what the user typed, and returns the text
/// without those group words.
///
/// Only the forms the chat understands are matched, and only when the group
/// actually exists. The text is compared as data, never read as an instruction.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/data/data.dart';

/// The result of looking for a group name in [text].
final class GroupMatch {
  const GroupMatch(this.text, this.group);

  /// The text with the group words removed (or the original text).
  final String text;

  /// The matched group, or null when none matched.
  final TaskGroup? group;
}

/// Day and time words that may surround a group phrase. The group phrase is
/// only accepted when everything after it is one of these (or the end).
final RegExp _dayTimeToken = RegExp(
  r"^(?:today|tomorrow|tonight|yesterday|morning|afternoon|evening|noon|"
  r"midnight|at|on|next|this|coming|am|pm|a\.m\.|p\.m\.|oclock|o'clock|"
  r"mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|"
  r"fri(?:day)?|sat(?:urday)?|sun(?:day)?|"
  r"jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|"
  r"july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|"
  r"dec(?:ember)?|"
  r"every|day|daily|weekdays?|week|by|the|of|in|"
  r"minutes?|mins?|hours?|"
  r"\d{1,4}(?::\d{2})?(?:st|nd|rd|th|am|pm|a\.m\.?|p\.m\.?)?|"
  r"[/.,:-])+$",
  caseSensitive: false,
);

bool _isDayTimeOnly(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return true;
  for (final part in trimmed.split(RegExp(r'\s+'))) {
    if (part.isEmpty) continue;
    if (!_dayTimeToken.hasMatch(part)) return false;
  }
  return true;
}

String _collapseSpaces(String text) =>
    text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Removes [match] from [text] and tidies spaces.
String _removeMatch(String text, RegExpMatch match) {
  final before = text.substring(0, match.start);
  final after = text.substring(match.end);
  return _collapseSpaces('$before $after');
}

RegExp _boundaryPattern(String body) {
  // Word boundaries that also work when the name starts/ends with a sign.
  // We require no letter/digit/_ on either side.
  return RegExp('(?<![a-zA-Z0-9_])$body(?![a-zA-Z0-9_])', caseSensitive: false);
}

String _escape(String name) => RegExp.escape(name);

List<RegExp> _patternsFor(TaskGroup group) {
  final name = _escape(group.name.trim());
  final noSpace = _escape(group.name.replaceAll(RegExp(r'\s+'), ''));
  final hashNames = <String>{name, noSpace};
  final patterns = <RegExp>[];

  // "in my <name> group" and "to <name> group" before the shorter "in <name>".
  patterns.add(_boundaryPattern('in\\s+my\\s+$name\\s+group'));
  // Only after "add" or "put": "go to study group" is a plan, not a group.
  patterns.add(
    _boundaryPattern(
      '(?<=^\\s*(?:please\\s+)?(?:add|put)\\s.*)to\\s+$name\\s+group',
    ),
  );
  patterns.add(_boundaryPattern('in\\s+$name'));

  for (final h in hashNames) {
    patterns.add(_boundaryPattern('#$h'));
  }
  return patterns;
}

/// Whether [r] is a task being added (or asks for its title).
bool isTaskAddResult(LocalAgentResult r) => switch (r) {
  AddTask() => true,
  NeedsTitle() => true,
  Several(:final results) => results.any(isTaskAddResult),
  _ => false,
};

/// Extracts a group from [text] only when [result] is a task add.
GroupMatch extractTaskGroup(
  String text,
  List<TaskGroup> groups,
  LocalAgentResult result,
) {
  if (!isTaskAddResult(result)) return GroupMatch(text, null);
  return extractGroup(text, groups);
}

/// Finds which existing [groups] (if any) is named in [text], and returns the
/// text with that group phrase removed.
///
/// - Only an existing group matches, case-insensitive, whole name.
/// - Forms: `in <name>`, `in my <name> group`, `to <name> group`, `#<name>`.
///   For `#<name>` spaces in the name may be left out.
/// - The group words may stand at the end, or just before or after day and time
///   words. Words that are not day or time may not follow the group phrase.
/// - Longest group name wins.
/// - No match, or removing the phrase would leave no text: returns [text]
///   unchanged with no group.
GroupMatch extractGroup(String text, List<TaskGroup> groups) {
  if (text.trim().isEmpty || groups.isEmpty) return GroupMatch(text, null);

  // Longest name first so it wins.
  final sorted = [...groups]
    ..sort((a, b) => b.name.trim().length.compareTo(a.name.trim().length));

  for (final group in sorted) {
    RegExpMatch? best;
    for (final pattern in _patternsFor(group)) {
      for (final match in pattern.allMatches(text)) {
        if (!_isDayTimeOnly(text.substring(match.end))) continue;
        // What is left must still hold a title, not only day and time words.
        if (_isDayTimeOnly(_removeMatch(text, match))) continue;
        final longer =
            best == null || match.end - match.start > best.end - best.start;
        if (longer) best = match;
      }
    }
    if (best != null) return GroupMatch(_removeMatch(text, best), group);
  }
  return GroupMatch(text, null);
}
