/// The chat bubbles on the Talk screen: the user's words with their marks,
/// Aurora's plain answers and the "Working on it" line.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../money/money_providers.dart';
import '../shared/shared.dart';
import 'talk_fix.dart';
import 'talk_money.dart';
import 'talk_text_format.dart';

/// A user bubble: dark pill, right aligned, with the understood parts
/// highlighted — titles blue, money green, and times and counts peach.
class TalkUserBubble extends StatelessWidget {
  const TalkUserBubble({
    super.key,
    required this.entry,
    this.showFix = false,
    this.fixing = false,
    this.onFix,
  });

  final UserEntry entry;

  /// Shows the "Fix what I heard" button under the bubble.
  final bool showFix;

  /// Whether this message is the one being corrected now.
  final bool fixing;

  final VoidCallback? onFix;

  static const double _maxWidth = 300;

  List<InlineSpan> _spans(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextStyle base = theme.text.talkBubble.copyWith(color: c.onpill);
    final List<TextMark> marks = List<TextMark>.of(entry.marks)
      ..sort((TextMark a, TextMark b) => a.start.compareTo(b.start));
    final List<InlineSpan> out = <InlineSpan>[];
    int i = 0;
    for (final TextMark mark in marks) {
      if (mark.start < i || mark.start > entry.text.length) continue;
      final int end = mark.end.clamp(mark.start, entry.text.length);
      if (mark.start > i) {
        out.add(TextSpan(text: entry.text.substring(i, mark.start)));
      }
      final Color bg = switch (mark.kind) {
        MarkKind.title => c.blue,
        MarkKind.money => c.money,
        MarkKind.time || MarkKind.amount => c.peach,
      };
      final Color fg = mark.kind == MarkKind.money ? c.moneyInk : c.ink;
      out.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              entry.text.substring(mark.start, end),
              style: base.copyWith(color: fg),
            ),
          ),
        ),
      );
      i = end;
    }
    if (i < entry.text.length) {
      out.add(TextSpan(text: entry.text.substring(i)));
    }
    if (out.isEmpty) out.add(const TextSpan(text: ''));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Widget bubble = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        decoration: BoxDecoration(
          color: c.pill,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(6),
          ),
        ),
        child: Semantics(
          label: entry.text,
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              style: theme.text.talkBubble.copyWith(color: c.onpill),
              children: _spans(context),
            ),
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.centerRight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          bubble,
          if (showFix && onFix != null)
            TalkFixButton(fixing: fixing, onPressed: onFix!),
        ],
      ),
    );
  }
}

/// A plain Aurora answer, with an optional button underneath.
class TalkTextBubble extends ConsumerWidget {
  const TalkTextBubble({super.key, required this.entry, this.onAction});

  final TextEntry entry;

  /// Opens the place the answer points to, when it has one.
  final VoidCallback? onAction;

  static const double _maxWidth = 300;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final TextStyle base = theme.text.talkBubble.copyWith(color: c.ink);
    final List<TalkBlock> blocks = parseTalkText(entry.text);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < blocks.length; i++) ...<Widget>[
                    if (i > 0 &&
                        !(blocks[i].kind == TalkBlockKind.listItem &&
                            blocks[i - 1].kind == TalkBlockKind.listItem))
                      SizedBox(
                        height: blocks[i].kind == TalkBlockKind.listItem
                            ? 8
                            : 10,
                      ),
                    _TalkBlockView(
                      block: blocks[i],
                      style: base,
                      currency: currency,
                    ),
                  ],
                ],
              ),
            ),
            if (entry.action != null && onAction != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: AuroraPressable(
                  onTap: onAction,
                  semanticLabel: _actionLabel(entry.action!),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 48,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          _actionLabel(entry.action!),
                          style: theme.text.link.copyWith(color: c.link),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _actionLabel(TextAction action) => switch (action) {
    TextAction.openCamera => 'Open camera',
    TextAction.openKeys => 'Add a key',
    TextAction.openMemory => 'Open memory',
  };
}

/// One formatted block of an answer. List rows use a fixed marker column so
/// wrapped lines hang under the words, not under the marker.
class _TalkBlockView extends StatelessWidget {
  const _TalkBlockView({
    required this.block,
    required this.style,
    required this.currency,
  });

  final TalkBlock block;
  final TextStyle style;
  final String currency;

  List<InlineSpan> _spans() {
    final List<InlineSpan> out = <InlineSpan>[];
    for (final TalkSpan span in block.spans) {
      final TextStyle spanStyle = span.bold
          ? style.copyWith(fontWeight: FontWeight.w500)
          : style;
      final List<MoneySpan> money = findMoneySpans(span.text, currency);
      if (money.isEmpty) {
        out.add(
          TextSpan(
            text: span.text,
            style: span.bold
                ? const TextStyle(fontWeight: FontWeight.w500)
                : null,
          ),
        );
        continue;
      }
      var i = 0;
      for (final MoneySpan part in money) {
        if (part.start > i) {
          out.add(
            TextSpan(
              text: span.text.substring(i, part.start),
              style: span.bold
                  ? const TextStyle(fontWeight: FontWeight.w500)
                  : null,
            ),
          );
        }
        out.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: TalkMoneyChip(
              text: span.text.substring(part.start, part.end),
              style: spanStyle,
            ),
          ),
        );
        i = part.end;
      }
      if (i < span.text.length) {
        out.add(
          TextSpan(
            text: span.text.substring(i),
            style: span.bold
                ? const TextStyle(fontWeight: FontWeight.w500)
                : null,
          ),
        );
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (block.kind == TalkBlockKind.listItem) {
      return Semantics(
        label: '${block.marker} ${block.plainText}',
        excludeSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: 22, child: Text(block.marker, style: style)),
            Expanded(
              child: Text.rich(TextSpan(style: style, children: _spans())),
            ),
          ],
        ),
      );
    }
    return Semantics(
      header: block.kind == TalkBlockKind.heading,
      label: block.plainText,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: block.kind == TalkBlockKind.heading
              ? style.copyWith(fontWeight: FontWeight.w500)
              : style,
          children: _spans(),
        ),
      ),
    );
  }
}

/// "Working on it" while an answer is on its way.
class TalkThinkingBubble extends StatelessWidget {
  const TalkThinkingBubble({super.key});

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(24),
          ),
        ),
        child: Text(
          'Working on it',
          style: theme.text.talkBubble.copyWith(color: c.mute),
        ),
      ),
    );
  }
}
