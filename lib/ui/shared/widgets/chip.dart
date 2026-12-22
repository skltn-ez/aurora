import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';
import 'pressable.dart';

/// Small rounded suggestion or filter chip.
class AuroraChip extends StatelessWidget {
  const AuroraChip({
    super.key,
    required this.label,
    this.onPressed,
    this.selected = false,
    this.backgroundColor,
    this.foregroundColor,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color background = backgroundColor ?? (selected ? c.pill : c.chip);
    final Color foreground = foregroundColor ?? (selected ? c.onpill : c.ink);
    final TextStyle style = theme.text.chip.copyWith(
      color: foreground,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    );

    return AuroraPressable(
      onTap: onPressed,
      enabled: onPressed != null,
      semanticLabel: semanticLabel ?? label,
      toggled: onPressed == null ? null : selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(theme.radii.pill),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(48, 44)),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(label, style: style, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }
}
