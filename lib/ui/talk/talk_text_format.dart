/// A small, pure reader that turns an answer's light Markdown into
/// paragraphs, rows and medium-weight words. The stored text is never
/// changed.
library;

enum TalkBlockKind { paragraph, listItem, heading }

final class TalkSpan {
  const TalkSpan(this.text, {this.bold = false});

  final String text;
  final bool bold;
}

final class TalkBlock {
  const TalkBlock({required this.kind, required this.spans, this.marker = ''});

  final TalkBlockKind kind;
  final List<TalkSpan> spans;

  /// The row's marker ("•" or "1.") for a list item, otherwise ''.
  final String marker;

  String get plainText => spans.map((TalkSpan s) => s.text).join();
}

/// A half-open range of an amount written with a currency.
final class MoneySpan {
  const MoneySpan(this.start, this.end);

  final int start;
  final int end;

  String textIn(String source) => source.substring(start, end);

  @override
  bool operator ==(Object other) =>
      other is MoneySpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'MoneySpan($start, $end)';
}

/// Finds amounts written with [currency] in [text], before or after the
/// number, with thousands separators and decimals.
///
/// A plain number, date, time, phone number or calorie count never matches,
/// because the currency has to sit right next to the number.
List<MoneySpan> findMoneySpans(String text, String currency) {
  final String cur = currency.trim();
  if (text.isEmpty || cur.isEmpty) return const <MoneySpan>[];
  final String token =
      RegExp.escape(cur) + (RegExp(r'^[A-Za-z]+$').hasMatch(cur) ? r'\.?' : '');
  const String number = r'(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?';
  final List<MoneySpan> found = <MoneySpan>[];
  void collect(RegExp pattern) {
    for (final RegExpMatch m in pattern.allMatches(text)) {
      found.add(MoneySpan(m.start, m.end));
    }
  }

  collect(
    RegExp(
      '(?<![A-Za-z0-9])$token[ \\t]*$number(?!\\d|,\\d|\\.\\d|:\\d)',
      caseSensitive: false,
    ),
  );
  collect(
    RegExp(
      '(?<![\\d.,:/-])$number(?!\\d|,\\d|\\.\\d|:\\d)[ \\t]*$token(?!'
      '[A-Za-z0-9])',
      caseSensitive: false,
    ),
  );
  if (found.isEmpty) return const <MoneySpan>[];
  found.sort((MoneySpan a, MoneySpan b) {
    final int byStart = a.start.compareTo(b.start);
    if (byStart != 0) return byStart;
    return b.end.compareTo(a.end);
  });
  final List<MoneySpan> out = <MoneySpan>[];
  var last = -1;
  for (final MoneySpan span in found) {
    if (span.start < last) continue;
    out.add(span);
    last = span.end;
  }
  return out;
}

final RegExp _tableSeparator = RegExp(r'^\|?[\s:|-]*-{2,}[\s:|-]*\|?$');

/// Reads the light formatting of an answer into blocks.
List<TalkBlock> parseTalkText(String source) {
  final String text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final List<String> lines = text.split('\n');
  final List<TalkBlock> out = <TalkBlock>[];
  List<TalkSpan> paragraph = <TalkSpan>[];

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    out.add(TalkBlock(kind: TalkBlockKind.paragraph, spans: paragraph));
    paragraph = <TalkSpan>[];
  }

  for (final String raw in lines) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }
    if (_tableSeparator.hasMatch(trimmed)) {
      flushParagraph();
      continue;
    }
    String content = trimmed;
    bool heading = false;
    final RegExpMatch? headingMatch = RegExp(r'^#{1,6}\s+(.*)$')
        .firstMatch(content);
    if (headingMatch != null) {
      content = headingMatch.group(1)!.trim();
      heading = true;
    } else if (content.startsWith('>')) {
      content = content.replaceFirst(RegExp(r'^>\s?'), '').trim();
    }
    if (!heading) {
      final RegExpMatch? listMatch = RegExp(r'^([-*•]|\d+\.)\s+(.*)$')
          .firstMatch(content);
      if (listMatch != null) {
        flushParagraph();
        final String rawMarker = listMatch.group(1)!;
        final String marker = RegExp(r'^\d+\.$').hasMatch(rawMarker)
            ? rawMarker
            : '•';
        final List<TalkSpan> spans = _inline(_plainTable(listMatch.group(2)!));
        if (spans.isEmpty) continue;
        out.add(
          TalkBlock(kind: TalkBlockKind.listItem, spans: spans, marker: marker),
        );
        continue;
      }
    }
    content = _plainTable(content);
    final List<TalkSpan> spans = _inline(content);
    if (spans.isEmpty) continue;
    if (heading) {
      flushParagraph();
      out.add(TalkBlock(kind: TalkBlockKind.heading, spans: spans));
      continue;
    }
    // The app's own answers break lines on purpose, so a break stays.
    if (paragraph.isNotEmpty) paragraph.add(const TalkSpan('\n'));
    paragraph.addAll(spans);
  }
  flushParagraph();
  return out;
}

/// Pipes become commas, so a table row reads as plain words.
String _plainTable(String line) {
  if (!line.contains('|')) return line;
  final List<String> cells = line
      .split('|')
      .map((String cell) => cell.trim())
      .where((String cell) => cell.isNotEmpty)
      .toList();
  return cells.join(', ');
}

List<TalkSpan> _inline(String raw) {
  String s = raw;
  // Links keep their words, never their brackets or address.
  s = s.replaceAllMapped(
    RegExp(r'\[([^\]]*)\]\([^)]*\)'),
    (Match m) => m.group(1)!,
  );
  s = s.replaceAll(RegExp(r'\[|\]'), '');
  s = s.replaceAll('`', '');
  s = s.replaceAll('~~', '');
  // _emphasis_ loses its markers, while snake_case keeps its underscore.
  s = s.replaceAllMapped(
    RegExp(r'(?<![A-Za-z0-9])_([^_\n]+)_(?![A-Za-z0-9])'),
    (Match m) => m.group(1)!,
  );
  s = s.replaceAll(RegExp(r'(?<![A-Za-z0-9])_+|_+(?![A-Za-z0-9])'), '');

  final List<String> parts = s.split('**');
  final List<TalkSpan> out = <TalkSpan>[];
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isEmpty) continue;
    // An unfinished ** is dropped: only a marker with a closing pair bolds.
    final bool bold = i.isOdd && i < parts.length - 1;
    out.add(TalkSpan(parts[i], bold: bold));
  }
  return out;
}
