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
