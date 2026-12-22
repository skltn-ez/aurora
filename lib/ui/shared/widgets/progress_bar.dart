import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';

/// Rounded progress bar used across Food, Money and Settings.
class AuroraProgressBar extends StatelessWidget {
  const AuroraProgressBar({
    super.key,
    required this.value,
    this.height = 12,
    this.color,
    this.trackColor,
    this.semanticLabel,
  });

  /// Progress from 0 to 1; values outside are clamped.
  final double value;
  final double height;
  final Color? color;
  final Color? trackColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double fraction = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final Color fill = color ?? c.actionBlue;
    final Color track = trackColor ?? c.track;
    final double radius = height / 2;
    final double endRadius = math.min(4, radius);
    final Duration duration = AuroraMotion.maybe(
      context,
      AuroraMotion.progress,
    );

    Widget bar = LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0;
        return SizedBox(
          height: height,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              children: <Widget>[
                Positioned.fill(child: ColoredBox(color: track)),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.ease,
                    width: width * fraction,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.horizontal(
                        right: Radius.circular(endRadius),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (semanticLabel != null) {
      bar = Semantics(
        container: true,
        label: semanticLabel,
        value: '${(fraction * 100).round()}%',
        child: ExcludeSemantics(child: bar),
      );
    }
    return bar;
  }
}
