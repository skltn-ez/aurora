/// The chat bubbles on the Talk screen: the user's words with their marks,
/// Aurora's plain answers and the "Working on it" line.
library;

import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../shared/shared.dart';
import 'talk_fix.dart';

/// A user bubble: dark pill, right aligned, with the understood parts
/// highlighted — titles blue, times and amounts peach.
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
      final Color bg = mark.kind == MarkKind.title ? c.blue : c.peach;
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
              style: base.copyWith(color: c.ink),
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
        child: Text.rich(
          TextSpan(
            style: theme.text.talkBubble.copyWith(color: c.onpill),
            children: _spans(context),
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
class TalkTextBubble extends StatelessWidget {
  const TalkTextBubble({super.key, required this.entry, this.onAction});

  final TextEntry entry;

  /// Opens the place the answer points to, when it has one.
  final VoidCallback? onAction;

  static const double _maxWidth = 300;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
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
              child: Text(
                entry.text,
                style: theme.text.talkBubble.copyWith(color: c.ink),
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
