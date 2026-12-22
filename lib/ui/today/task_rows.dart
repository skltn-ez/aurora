/// The animated checkbox and task row used on Today, Coming up and Agenda.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// The 26 px checkbox from the design, with the tick drawing itself in.
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({
    super.key,
    required this.done,
    required this.semanticLabel,
    this.onTap,
  });

  final bool done;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      toggled: onTap == null ? null : done,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 18, end: done ? 0 : 18),
            duration: AuroraMotion.maybe(context, AuroraMotion.tick),
            builder: (context, offset, _) => CustomPaint(
              size: const Size(26, 26),
              painter: _CheckPainter(
                done: done,
                tickOffset: offset,
                fill: c.actionBlue,
                edge: done ? c.actionBlue : c.boxEdge,
                tick: c.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({
    required this.done,
    required this.tickOffset,
    required this.fill,
    required this.edge,
    required this.tick,
  });

  final bool done;
  final double tickOffset;
  final Color fill;
  final Color edge;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Rect.fromLTWH(1.5, 1.5, 23, 23);
    final RRect rrect = RRect.fromRectAndRadius(box, const Radius.circular(8));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = done ? fill : Colors.transparent
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (!done || tickOffset >= 18) return;
    final Path path = Path()
      ..moveTo(7.5, 13.5)
      ..lineTo(11.5, 17.5)
      ..lineTo(19, 9);
    final metric = path.computeMetrics().first;
    final double length = metric.length;
    final Path partial = metric.extractPath(0, length * (1 - tickOffset / 18));
    canvas.drawPath(
      partial,
      Paint()
        ..color = tick
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CheckPainter old) =>
      old.done != done ||
      old.tickOffset != tickOffset ||
      old.fill != fill ||
      old.edge != edge ||
      old.tick != tick;
}

/// One Today / Coming up row: checkbox, title with optional repeat glyph,
/// and the time or day label on the right.
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.title,
    required this.done,
    required this.repeats,
    required this.trailing,
    required this.checkLabel,
    required this.onToggle,
    required this.onOpen,
  });

  final String title;
  final bool done;
  final bool repeats;
  final String trailing;
  final String checkLabel;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Row(
        children: <Widget>[
          Transform.translate(
            offset: const Offset(-9, 0),
            child: TaskCheckbox(
              done: done,
              semanticLabel: checkLabel,
              onTap: onToggle,
            ),
          ),
          Expanded(
            child: AuroraPressable(
              onTap: onOpen,
              semanticLabel: title,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // The title gets the room; the day and time take only
                    // what they need, wrapping onto a second line past half
                    // the row instead of squeezing the title.
                    final double trailingCap = constraints.maxWidth * 0.5;
                    return Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            title,
                            style: theme.text.body16.copyWith(
                              color: done ? c.mute2 : c.ink,
                              decoration: done
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                        if (repeats) ...<Widget>[
                          const SizedBox(width: 12),
                          Semantics(
                            label: 'Repeats',
                            child: Icon(Icons.sync, size: 17, color: c.mute2),
                          ),
                        ],
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: trailingCap),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text(
                              trailing,
                              textAlign: TextAlign.right,
                              style: theme.text.body15.copyWith(color: c.mute2),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
