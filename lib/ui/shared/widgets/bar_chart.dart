import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import '../fonts.dart';
import 'pressable.dart';

/// One column in [AuroraBarChart].
@immutable
class AuroraBar {
  const AuroraBar({
    required this.day,
    required this.value,
    required this.color,
    this.valueLabel = '',
    this.selected = false,
    this.semanticLabel,
  });

  final String day;
  final double value;
  final Color color;
  final String valueLabel;
  final bool selected;
  final String? semanticLabel;
}

/// Seven-column weekly bar chart from Insights and Analytics.
class AuroraBarChart extends StatelessWidget {
  const AuroraBarChart({
    super.key,
    required this.bars,
    this.barMaxHeight = 136,
    this.goalValue,
    this.goalLabel,
    this.onBarTap,
  });

  final List<AuroraBar> bars;
  final double barMaxHeight;
  final double? goalValue;
  final String? goalLabel;
  final ValueChanged<int>? onBarTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final double labelHeight = scaler.scale(14) * 1.45;
    final double dayHeight = scaler.scale(14) * 1.45 + 8;
    final Duration duration = AuroraMotion.maybe(
      context,
      const Duration(milliseconds: 400),
    );

    double maxValue = 0;
    for (final AuroraBar bar in bars) {
      if (bar.value.isFinite && bar.value > maxValue) {
        maxValue = bar.value;
      }
    }
    if (goalValue != null && goalValue!.isFinite && goalValue! > maxValue) {
      maxValue = goalValue!;
    }
    if (maxValue <= 0) {
      maxValue = 1;
    }

    Widget chart = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        for (int i = 0; i < bars.length; i++)
          Expanded(
            child: AuroraPressable(
              onTap: onBarTap == null ? null : () => onBarTap!(i),
              button: onBarTap != null,
              semanticLabel:
                  bars[i].semanticLabel ??
                  '${bars[i].day}${bars[i].valueLabel.isEmpty ? '' : ', ${bars[i].valueLabel}'}',
              toggled: onBarTap == null ? null : bars[i].selected,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    height: labelHeight,
                    width: double.infinity,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          bars[i].valueLabel,
                          maxLines: 1,
                          softWrap: false,
                          style: theme.text.body14Semi.copyWith(color: c.ink),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: barMaxHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: duration,
                        curve: const Cubic(0.3, 0.9, 0.2, 1),
                        width: 24,
                        height: bars[i].value.isFinite
                            ? (bars[i].value / maxValue * barMaxHeight).clamp(
                                0.0,
                                barMaxHeight,
                              )
                            : 0,
                        decoration: BoxDecoration(
                          color: bars[i].color,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: dayHeight,
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            bars[i].day,
                            maxLines: 1,
                            softWrap: false,
                            style: auroraSans(
                              fontSize: 14,
                              fontWeight: bars[i].selected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              height: 1.35,
                              color: bars[i].selected ? c.ink : c.mute,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    if (goalValue != null && bars.isNotEmpty) {
      final double goalFraction = (goalValue! / maxValue).clamp(0.0, 1.0);
      final double goalTop = labelHeight + (1 - goalFraction) * barMaxHeight;
      chart = Stack(
        children: <Widget>[
          chart,
          Positioned(
            left: 0,
            right: 0,
            top: math.max(0.0, goalTop - 1),
            height: 2,
            child: IgnorePointer(
              child: Semantics(
                label: goalLabel,
                child: CustomPaint(painter: _DashedLinePainter(c.mute3)),
              ),
            ),
          ),
        ],
      );
    }

    final String? chartLabel = goalLabel;
    if (chartLabel != null && goalValue != null) {
      chart = Semantics(container: true, label: chartLabel, child: chart);
    }
    return chart;
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    const double dash = 5;
    const double gap = 4;
    double x = 0;
    while (x < size.width) {
      final double end = math.min(x + dash, size.width);
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(end, size.height / 2),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
