import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import 'pressable.dart';
import 'stretch_blob.dart';

/// The floating glass dock: four tabs with the stretching blob and a round
/// mic button for Talk.
class AuroraDock extends StatelessWidget {
  const AuroraDock({
    super.key,
    required this.selectedIndex,
    required this.onTabSelected,
    this.onTalk,
    this.tabs = defaultTabs,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
    this.semanticLabel = 'Main',
    this.talkLabel = 'Talk to Aurora',
  });

  static const List<String> defaultTabs = <String>[
    'Today',
    'Food',
    'Money',
    'Insights',
  ];

  final int selectedIndex;
  final ValueChanged<int>? onTabSelected;
  final VoidCallback? onTalk;
  final List<String> tabs;
  final EdgeInsetsGeometry margin;
  final String semanticLabel;
  final String talkLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int index = tabs.isEmpty
        ? 0
        : selectedIndex.clamp(0, tabs.length - 1).toInt();
    final double height = 56;

    final Widget glass = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(theme.radii.r999),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color.fromRGBO(20, 30, 45, 0.12),
            offset: Offset(0, 6),
            blurRadius: 20,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(theme.radii.r999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.glass,
              borderRadius: BorderRadius.circular(theme.radii.r999),
              border: Border.all(color: c.edge, width: 1),
            ),
            child: SizedBox(
              height: height,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AuroraStretchBlob(
                        count: tabs.isEmpty ? 1 : tabs.length,
                        selectedIndex: index,
                        inset: 4,
                        color: c.blob,
                        radius: theme.radii.r999,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: <Widget>[
                        for (int i = 0; i < tabs.length; i++)
                          Expanded(
                            child: _DockTab(
                              label: tabs[i],
                              selected: i == index,
                              onTap: onTabSelected == null
                                  ? null
                                  : () => onTabSelected!(i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final Widget nav = Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: glass,
    );

    final Widget mic = AuroraPressable(
      onTap: onTalk,
      enabled: onTalk != null,
      semanticLabel: talkLabel,
      child: SizedBox(
        width: 56,
        height: 56,
        child: DecoratedBox(
          decoration: BoxDecoration(color: c.pill, shape: BoxShape.circle),
          child: Center(
            child: CustomPaint(
              size: const Size(24, 24),
              painter: _MicPainter(c.onpill),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: margin,
      child: SizedBox(
        height: height,
        child: Row(
          children: <Widget>[
            Expanded(child: nav),
            const SizedBox(width: 8),
            mic,
          ],
        ),
      ),
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Duration duration = AuroraMotion.maybe(context, AuroraMotion.color);
    return AuroraPressable(
      onTap: onTap,
      enabled: onTap != null,
      semanticLabel: label,
      selected: selected,
      child: SizedBox(
        height: 48,
        width: double.infinity,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: theme.text.dock.copyWith(
                  color: selected ? c.ink : c.mid,
                ),
                child: Text(label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MicPainter extends CustomPainter {
  const _MicPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = math.min(size.width, size.height) / 22;
    canvas.save();
    canvas.translate(
      (size.width - 22 * scale) / 2,
      (size.height - 22 * scale) / 2,
    );
    canvas.scale(scale);

    final Paint fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, 2.5, 6, 10.5),
        const Radius.circular(3),
      ),
      fill,
    );
    final Path path = Path()
      ..addArc(
        Rect.fromCircle(center: const Offset(11, 10.5), radius: 6.5),
        0,
        math.pi,
      )
      ..moveTo(11, 17)
      ..lineTo(11, 19.5);
    canvas.drawPath(path, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MicPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
