import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';
import '../fonts.dart';
import 'icon_button.dart';
import 'pressable.dart';

/// A minus / value / plus control.
class AuroraStepper extends StatelessWidget {
  const AuroraStepper({
    super.key,
    required this.value,
    required this.semanticLabel,
    required this.onDecrease,
    required this.onIncrease,
    this.valueMinWidth = 92,
    this.decreaseLabel,
    this.increaseLabel,
    this.onValueTap,
  });

  final String value;
  final String semanticLabel;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;
  final double valueMinWidth;
  final String? decreaseLabel;
  final String? increaseLabel;

  /// Opens a place to type the value. The value is underlined when set.
  final VoidCallback? onValueTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    const double buttonFootprint = 48;
    const double buttons = buttonFootprint * 2;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : double.infinity;
        final double maxCell = available.isFinite
            ? math.max(0.0, available - buttons)
            : double.infinity;
        final double minCell = maxCell.isFinite
            ? math.min(valueMinWidth, maxCell)
            : valueMinWidth;
        final double maxWidth = maxCell.isFinite
            ? math.max(minCell, maxCell)
            : double.infinity;

        final Widget valueBox = ConstrainedBox(
          constraints: BoxConstraints(minWidth: minCell, maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style:
                      auroraSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: c.ink,
                      ).copyWith(
                        decoration: onValueTap == null
                            ? null
                            : TextDecoration.underline,
                        decorationStyle: TextDecorationStyle.dotted,
                        decorationColor: c.mute,
                      ),
                ),
              ),
            ),
          ),
        );

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AuroraIconButton(
              icon: CustomPaint(
                size: const Size(16, 16),
                painter: _StepGlyphPainter(plus: false, color: c.ink),
              ),
              semanticLabel: decreaseLabel ?? 'Less, $semanticLabel',
              onPressed: onDecrease,
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 16,
            ),
            if (onValueTap == null)
              valueBox
            else
              AuroraPressable(
                onTap: onValueTap,
                semanticLabel: 'Type $semanticLabel, now $value',
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: valueBox,
                  ),
                ),
              ),
            AuroraIconButton(
              icon: CustomPaint(
                size: const Size(16, 16),
                painter: _StepGlyphPainter(plus: true, color: c.ink),
              ),
              semanticLabel: increaseLabel ?? 'More, $semanticLabel',
              onPressed: onIncrease,
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 16,
            ),
          ],
        );
      },
    );
  }
}

class _StepGlyphPainter extends CustomPainter {
  const _StepGlyphPainter({required this.plus, required this.color});

  final bool plus;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final double w = size.width;
    final double h = size.height;
    canvas.drawLine(
      Offset(w * 2 / 16, h / 2),
      Offset(w * 14 / 16, h / 2),
      paint,
    );
    if (plus) {
      canvas.drawLine(
        Offset(w / 2, h * 2 / 16),
        Offset(w / 2, h * 14 / 16),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StepGlyphPainter oldDelegate) {
    return oldDelegate.plus != plus || oldDelegate.color != color;
  }
}
