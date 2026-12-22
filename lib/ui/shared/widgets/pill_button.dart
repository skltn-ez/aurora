import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';
import 'pressable.dart';

/// The visual flavours of [AuroraPillButton].
enum AuroraPillButtonKind { primary, soft, danger, disabled }

/// The design's fully rounded action button.
class AuroraPillButton extends StatelessWidget {
  const AuroraPillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.kind = AuroraPillButtonKind.primary,
    this.minHeight = 56,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    this.icon,
    this.textStyle,
    this.expanded = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final AuroraPillButtonKind kind;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final Widget? icon;
  final TextStyle? textStyle;
  final bool expanded;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool disabled =
        kind == AuroraPillButtonKind.disabled || onPressed == null;
    final Color background;
    final Color foreground;
    if (disabled) {
      background = c.track;
      foreground = c.mute3;
    } else {
      switch (kind) {
        case AuroraPillButtonKind.primary:
          background = c.pill;
          foreground = c.onpill;
        case AuroraPillButtonKind.soft:
          background = c.soft;
          foreground = c.ink;
        case AuroraPillButtonKind.danger:
          background = c.redsoft;
          foreground = c.redink;
        case AuroraPillButtonKind.disabled:
          background = c.track;
          foreground = c.mute3;
      }
    }

    final TextStyle style = (textStyle ?? theme.text.button17).copyWith(
      color: foreground,
    );
    final Widget content = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: <Widget>[
        if (icon != null)
          IconTheme(
            data: IconThemeData(color: foreground, size: 20),
            child: icon!,
          ),
        Text(label, style: style, textAlign: TextAlign.center),
      ],
    );

    Widget button = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(theme.radii.pill),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(48, minHeight)),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(padding: padding, child: content),
        ),
      ),
    );
    if (expanded) {
      button = SizedBox(width: double.infinity, child: button);
    }

    return AuroraPressable(
      onTap: disabled ? null : onPressed,
      enabled: !disabled,
      semanticLabel: semanticLabel ?? label,
      child: button,
    );
  }
}
