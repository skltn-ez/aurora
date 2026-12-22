import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';

/// A flat card with the design's rounded corners.
class AuroraCard extends StatelessWidget {
  const AuroraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius,
    this.color,
    this.clipBehavior = Clip.none,
    this.margin,
    this.width,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;
  final Color? color;
  final Clip clipBehavior;
  final EdgeInsetsGeometry? margin;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return Container(
      width: width,
      margin: margin,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(
        color: color ?? theme.card,
        borderRadius: BorderRadius.circular(radius ?? theme.radii.r28),
      ),
      padding: padding,
      child: child,
    );
  }
}
