/// Internal text and span helpers for the local agent.
library;

import 'models.dart';

String blankRanges(String text, Iterable<AgentSpan> ranges) {
  final List<AgentSpan> sorted =
      ranges.where((AgentSpan span) => span.end > span.start).toList()
        ..sort((AgentSpan a, AgentSpan b) => a.start.compareTo(b.start));

  final List<AgentSpan> merged = <AgentSpan>[];
  for (final AgentSpan span in sorted) {
    final int start = span.start.clamp(0, text.length);
    final int end = span.end.clamp(start, text.length);
    if (merged.isNotEmpty && start <= merged.last.end) {
      final AgentSpan last = merged.removeLast();
      merged.add(AgentSpan(last.start, end > last.end ? end : last.end));
    } else {
      merged.add(AgentSpan(start, end));
    }
  }

  final StringBuffer buffer = StringBuffer();
  int cursor = 0;
  for (final AgentSpan span in merged) {
    if (span.start > cursor) {
      buffer.write(text.substring(cursor, span.start));
    }
    buffer.write(' ' * (span.end - span.start));
    cursor = span.end;
  }
  if (cursor < text.length) {
    buffer.write(text.substring(cursor));
  }
  return buffer.toString();
}

String collapseWhitespace(String value) {
  return value.trim().replaceAll(RegExp(r'\s+'), ' ');
}

AgentSpan? nonBlankSpan(String blanked) {
  if (blanked.trim().isEmpty) {
    return null;
  }
  final int start = blanked.length - blanked.trimLeft().length;
  final int end = blanked.trimRight().length;
  if (start >= end) {
    return null;
  }
  return AgentSpan(start, end);
}

AgentSpan? captureSpan(String source, RegExpMatch match, int group) {
  final String? captured = match.group(group);
  if (captured == null) {
    return null;
  }
  final String full = match.group(0)!;
  final int relative = full.lastIndexOf(captured);
  if (relative < 0) {
    return null;
  }
  return AgentSpan(
    match.start + relative,
    match.start + relative + captured.length,
  );
}

String capitalizeFirst(String value) {
  if (value.isEmpty) {
    return value;
  }
  final String first = value.substring(0, 1).toUpperCase();
  return first + value.substring(1);
}

String trimTrailingSentencePunctuation(String value) {
  return value.replaceFirst(RegExp(r'[.!]+$'), '').trim();
}

/// Adds ranges for leading/trailing filler words on [blanked] so the caller
/// can read the remaining middle text. The ranges are relative to [text].
/// [trailingWords] defaults to [wordsPattern] when omitted.
void stripEdgeWords(
  String text,
  List<AgentSpan> ranges,
  String wordsPattern, {
  String? trailingWords,
}) {
  final RegExp leading = RegExp(
    '^\\s*(?:$wordsPattern)\\b[\\s,:-]*',
    caseSensitive: false,
  );
  final RegExp trailing = RegExp(
    '[\\s,:-]*\\b(?:${trailingWords ?? wordsPattern})\\s*\$',
    caseSensitive: false,
  );
  for (int i = 0; i < 12; i++) {
    final String blanked = blankRanges(text, ranges);
    final RegExpMatch? lead = leading.firstMatch(blanked);
    if (lead != null && lead.end > lead.start) {
      ranges.add(AgentSpan(lead.start, lead.end));
      continue;
    }
    final RegExpMatch? tail = trailing.firstMatch(blanked);
    if (tail != null && tail.end > tail.start) {
      ranges.add(AgentSpan(tail.start, tail.end));
      continue;
    }
    break;
  }
}

String stripTrailingPunctuationWithRange(String text, List<AgentSpan> ranges) {
  final RegExpMatch? match = RegExp(r'[.!]+\s*$').firstMatch(text);
  if (match != null) {
    ranges.add(AgentSpan(match.start, match.end));
  }
  return blankRanges(text, ranges);
}

final RegExp _dottedMeridiem = RegExp(
  r'(\d\s*)([ap])\.\s?m\b\.?',
  caseSensitive: false,
);

/// Writes "1:00 a.m." as "1:00   am", the way phones spell a heard time.
///
/// The length stays the same, so spans still fit the user's own text.
String plainMeridiem(String text) => text.replaceAllMapped(
  _dottedMeridiem,
  (Match m) =>
      '${m.group(1)}${'${m.group(2)}m'.padLeft(m.group(0)!.length - m.group(1)!.length)}',
);

/// Strips name wrappers and trailing repeat/join words that are not part of the
/// name itself, extending [ranges]. [hasWhen] is true when a repeat, day or
/// time phrase was found.
void stripNameSyntax(
  String text,
  List<AgentSpan> ranges, {
  required bool hasWhen,
}) {
  _stripLeadingCommandLabel(text, ranges);
  _stripNameStart(text, ranges);
  if (hasWhen) {
    _stripTrailingJoinWords(text, ranges);
  }
  _stripSurroundingQuotes(text, ranges);
}

void _stripLeadingCommandLabel(String text, List<AgentSpan> ranges) {
  final String blanked = blankRanges(text, ranges);
  final int start = blanked.indexOf(RegExp(r'\S'));
  if (start < 0) return;
  final String before = text.substring(0, start);
  final bool afterCommand = RegExp(
    r'\b(?:add|create|make|new|set|remind\s+me\s+about)\b',
    caseSensitive: false,
  ).hasMatch(before);
  if (!afterCommand) return;
  final RegExp label = RegExp(
    r'^(?:(?:a|an|the|my)\s+)?(?:new\s+)?(?:habits?|routines?|tasks?|reminders?|remainders?|to-?dos?)\b\s*:?\s*',
    caseSensitive: false,
  );
  final String rest = blanked.substring(start);
  final RegExpMatch? m = label.firstMatch(rest);
  if (m == null) return;
  // Only strip the label when followed by a name wrapper or when the
  // command is clearly "add/create/make/set (new) task/reminder/todo ...".
  final String after = rest.substring(m.end);
  final bool hasWrapper = RegExp(
    r'^(?:with\s+the\s+(?:name|title)|name\s+is|named|called|titled)\b',
    caseSensitive: false,
  ).hasMatch(after);
  final bool taskLabel = RegExp(
    r'^(?:(?:a|an|the|my)\s+)?(?:new\s+)?(?:tasks?|reminders?|remainders?|to-?dos?)\b',
    caseSensitive: false,
  ).hasMatch(rest);
  if (!hasWrapper && !taskLabel) return;
  ranges.add(AgentSpan(start, start + m.end));
}

void _stripNameStart(String text, List<AgentSpan> ranges) {
  final String blanked = blankRanges(text, ranges);
  final int start = blanked.indexOf(RegExp(r'\S'));
  if (start < 0) return;
  final String before = text.substring(0, start);
  final bool afterNameWord = RegExp(
    r'\b(?:habits?|routines?|tasks?|reminders?|remainders?|to-?dos?)\b\s*[:,]?\s*$',
    caseSensitive: false,
  ).hasMatch(before);
  if (!afterNameWord) return;

  final RegExp leading = RegExp(
    r'^(?:with\s+the\s+name|with\s+the\s+title|name\s+is|named|called|titled)'
    r'\s*:?\s*',
    caseSensitive: false,
  );
  final String rest = blanked.substring(start);
  final RegExpMatch? m = leading.firstMatch(rest);
  if (m == null) return;
  ranges.add(AgentSpan(start, start + m.end));
}

void _stripTrailingJoinWords(String text, List<AgentSpan> ranges) {
  final RegExp trailing = RegExp(
    r'[\s,]+(?:(?:and|that|which)\s+)?'
    r'(?:and\s+it\s+repeats|that\s+repeats|which\s+repeats|'
    r'it\s+repeats|and\s+repeat\s+it|and\s+set\s+the\s+time\s+to|'
    r'and\s+set\s+it\s+to|and\s+remind\s+me|'
    r'set\s+the\s+time\s+to|set\s+it\s+to|remind\s+me|'
    r'repeats|repeating|repeat|at)'
    r'\s*$',
    caseSensitive: false,
  );
  for (int i = 0; i < 6; i++) {
    final String blanked = blankRanges(text, ranges);
    final RegExpMatch? m = trailing.firstMatch(blanked);
    if (m == null || m.end <= m.start) break;
    if (blanked.substring(0, m.start).trim().isEmpty) break;
    ranges.add(AgentSpan(m.start, m.end));
  }
}

void _stripSurroundingQuotes(String text, List<AgentSpan> ranges) {
  final String blanked = blankRanges(text, ranges);
  final String trimmedLeft = blanked.trimLeft();
  final int leftTrim = blanked.length - trimmedLeft.length;
  final String trimmed = trimmedLeft.trimRight();
  final int end = leftTrim + trimmed.length;
  if (trimmed.length < 2) return;
  final String open = text[leftTrim];
  final String? close = switch (open) {
    '"' => '"',
    "'" => "'",
    '\u201C' => '\u201D',
    '\u2018' => '\u2019',
    _ => null,
  };
  if (close == null || text[end - 1] != close) return;
  ranges.add(AgentSpan(leftTrim, leftTrim + 1));
  ranges.add(AgentSpan(end - 1, end));
}
