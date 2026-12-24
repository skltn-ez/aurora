/// The soft money highlight used wherever an amount appears in Talk.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'talk_text_format.dart';

/// One amount, in its own soft green chip.
class TalkMoneyChip extends StatelessWidget {
  const TalkMoneyChip({super.key, required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextStyle base = style ?? theme.text.body15Medium;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: c.money,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: base.copyWith(color: c.moneyInk)),
    );
  }
}

/// [text] with every amount in [currency] highlighted in its own chip.
class TalkMoneyText extends StatelessWidget {
  const TalkMoneyText({
    super.key,
    required this.text,
    required this.style,
    required this.currency,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle style;
  final String currency;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final List<MoneySpan> spans = findMoneySpans(text, currency);
    if (spans.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final List<InlineSpan> children = <InlineSpan>[];
    var i = 0;
    for (final MoneySpan span in spans) {
      if (span.start > i) {
        children.add(TextSpan(text: text.substring(i, span.start)));
      }
      children.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: TalkMoneyChip(
            text: text.substring(span.start, span.end),
            style: style,
          ),
        ),
      );
      i = span.end;
    }
    if (i < text.length) children.add(TextSpan(text: text.substring(i)));
    return Text.rich(
      TextSpan(style: style, children: children),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
