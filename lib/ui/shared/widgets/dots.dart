import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import 'pressable.dart';

/// Pill-shaped page dots with a 48 px touch target per dot.
class AuroraDots extends StatelessWidget {
  const AuroraDots({
    super.key,
    required this.count,
    required this.selectedIndex,
    this.onSelected,
    this.semanticLabels,
    this.colors,
    this.activeColor,
    this.inactiveColor,
    this.dotHeight = 8,
    this.activeWidth = 22,
    this.inactiveWidth = 8,
  });

  final int count;
  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final List<String>? semanticLabels;
  final List<Color>? colors;
  final Color? activeColor;
  final Color? inactiveColor;
  final double dotHeight;
  final double activeWidth;
  final double inactiveWidth;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Duration duration = AuroraMotion.maybe(context, AuroraMotion.color);
    final Widget row = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < count; i++)
          AuroraPressable(
            onTap: onSelected == null ? null : () => onSelected!(i),
            button: onSelected != null,
            semanticLabel:
                (semanticLabels != null && i < semanticLabels!.length)
                ? semanticLabels![i]
                : 'Show item ${i + 1}',
            selected: i == selectedIndex,
            child: SizedBox(
              width: math.max(48, activeWidth + 8),
              height: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOut,
                  width: i == selectedIndex ? activeWidth : inactiveWidth,
                  height: dotHeight,
                  decoration: BoxDecoration(
                    color: (colors != null && i < colors!.length)
                        ? colors![i]
                        : (i == selectedIndex
                              ? (activeColor ?? c.ink)
                              : (inactiveColor ?? c.line)),
                    borderRadius: BorderRadius.circular(dotHeight / 2),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    if (count <= 4) {
      return Center(child: row);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[row]),
    );
  }
}
