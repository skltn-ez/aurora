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
