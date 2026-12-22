import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';

/// One meal's share of the segmented meal bar. Values are fractions of the
/// daily goal (0 to 1).
@immutable
class AuroraMealSegment {
  const AuroraMealSegment({
    required this.value,
    required this.color,
    this.semanticLabel,
  });

  final double value;
  final Color color;
  final String? semanticLabel;
}

/// The segmented meal bar on Food: one block per meal plus the remaining track.
class AuroraMealBar extends StatelessWidget {
  const AuroraMealBar({
    super.key,
    required this.segments,
    this.height = 36,
    this.remainingColor,
    this.semanticLabel,
  });

  final List<AuroraMealSegment> segments;
  final double height;
  final Color? remainingColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<AuroraMealSegment> positive = segments
        .where((AuroraMealSegment s) => s.value.isFinite && s.value > 0)
        .toList(growable: false);
    double sum = 0;
    for (final AuroraMealSegment s in positive) {
      sum += s.value;
    }
    final double used = math.min(1.0, sum);
    final double remaining = math.max(0.0, 1.0 - used);

    final List<Widget> pieces = <Widget>[];
    void addGap() {
      if (pieces.isNotEmpty) {
        pieces.add(const SizedBox(width: 2));
      }
    }

    for (final AuroraMealSegment s in positive) {
      final int flex = math.max(1, (s.value * 1000).round());
      addGap();
      Widget piece = Container(
        height: height,
        decoration: BoxDecoration(
          color: s.color,
          borderRadius: BorderRadius.circular(4),
        ),
      );
      if (s.semanticLabel != null) {
        piece = Semantics(label: s.semanticLabel, child: piece);
      }
      pieces.add(Expanded(flex: flex, child: piece));
    }
    if (remaining > 0.0001 || pieces.isEmpty) {
      final int flex = pieces.isEmpty
          ? 1000
          : math.max(1, (remaining * 1000).round());
      addGap();
      pieces.add(
        Expanded(
          flex: flex,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: remainingColor ?? c.track,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      );
    }

    Widget bar = ClipRRect(
      borderRadius: BorderRadius.circular(theme.radii.r12),
      child: ColoredBox(
        color: c.card,
        child: SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: pieces,
          ),
        ),
      ),
    );
    if (semanticLabel != null) {
      bar = Semantics(
        container: true,
        label: semanticLabel,
        child: ExcludeSemantics(child: bar),
      );
    }
    return bar;
  }
}
