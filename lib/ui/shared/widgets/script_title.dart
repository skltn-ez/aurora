import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';

/// Yellowtail script title used for page and section headers.
class AuroraScriptTitle extends StatelessWidget {
  const AuroraScriptTitle(
    this.text, {
    super.key,
    this.style,
    this.color,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final Color? color;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final TextStyle base = style ?? theme.text.script38;
    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      style: base.copyWith(color: color ?? theme.ink),
    );
  }
}
