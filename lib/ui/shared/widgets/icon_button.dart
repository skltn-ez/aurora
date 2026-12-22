import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';
import 'pressable.dart';

/// A round icon button with a 48 px touch target and a smaller visual circle.
class AuroraIconButton extends StatelessWidget {
  const AuroraIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.backgroundColor,
    this.foregroundColor,
    this.iconSize = 24,
    this.visualSize = 44,
  });

  final Widget icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double iconSize;
  final double visualSize;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool enabled = onPressed != null;
    final Color background = backgroundColor ?? (enabled ? c.soft : c.track);
    final Color foreground = foregroundColor ?? (enabled ? c.ink : c.mute3);
    final double touchSize = math.max(48, visualSize);
    final double circle = math.min(visualSize, touchSize);

    return AuroraPressable(
      onTap: onPressed,
      enabled: enabled,
      semanticLabel: semanticLabel,
      child: SizedBox(
        width: touchSize,
        height: touchSize,
        child: Center(
          child: Container(
            width: circle,
            height: circle,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: IconTheme(
              data: IconThemeData(color: foreground, size: iconSize),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}
