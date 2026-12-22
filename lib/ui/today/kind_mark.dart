/// Kind marks for agenda and Today rows: task checkbox, bill receipt,
/// habit ring, and event calendar page.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// The 26 px task checkbox, same drawing as the existing Today checkbox.
class TaskKindMark extends StatelessWidget {
  const TaskKindMark({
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
    final AuroraColors c = AuroraTheme.of(context).colors;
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
              painter: _TaskBoxPainter(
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

class _TaskBoxPainter extends CustomPainter {
  const _TaskBoxPainter({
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
    final RRect rrect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.5, 1.5, 23, 23),
      const Radius.circular(8),
    );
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
  bool shouldRepaint(covariant _TaskBoxPainter old) =>
      old.done != done ||
      old.tickOffset != tickOffset ||
      old.fill != fill ||
      old.edge != edge ||
      old.tick != tick;
}

/// Green receipt mark for a bill. Two lines when open, a tick when paid.
class BillKindMark extends StatelessWidget {
  const BillKindMark({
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
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      toggled: onTap == null ? null : done,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: CustomPaint(
            size: const Size(26, 26),
            painter: _BillPainter(done: done),
          ),
        ),
      ),
    );
  }
}

class _BillPainter extends CustomPainter {
  const _BillPainter({required this.done});
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    final Path receipt = Path()
      ..moveTo(4, 4.5)
      ..arcToPoint(
        const Offset(6.5, 2),
        radius: const Radius.circular(2.5),
        clockwise: true,
      )
      ..lineTo(19.5, 2)
      ..arcToPoint(
        const Offset(22, 4.5),
        radius: const Radius.circular(2.5),
        clockwise: true,
      )
      ..lineTo(22, 24)
      ..lineTo(19, 22)
      ..lineTo(16, 24)
      ..lineTo(13, 22)
      ..lineTo(10, 24)
      ..lineTo(7, 22)
      ..lineTo(4, 24)
      ..close();
    canvas.drawPath(
      receipt,
      Paint()
        ..color = const Color(0xFF93D90A)
        ..style = PaintingStyle.fill,
    );
    final Path mark = done
        ? (Path()
            ..moveTo(8.5, 12.5)
            ..lineTo(11.7, 15.7)
            ..lineTo(17.5, 9.2))
        : (Path()
            ..moveTo(9, 9)
            ..lineTo(17, 9)
            ..moveTo(9, 14)
            ..lineTo(14, 14));
    canvas.drawPath(
      mark,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BillPainter old) => old.done != done;
}

/// Ring mark for a habit, showing how much of today is done.
class HabitKindMark extends StatelessWidget {
  const HabitKindMark({
    super.key,
    required this.share,
    required this.semanticLabel,
    this.onTap,
  });

  /// 0..1 share of the goal reached.
  final double share;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: CustomPaint(
            size: const Size(28, 28),
            painter: _HabitRingPainter(
              share: share.clamp(0.0, 1.0),
              track: c.track,
              fill: c.gtext,
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitRingPainter extends CustomPainter {
  const _HabitRingPainter({
    required this.share,
    required this.track,
    required this.fill,
  });
  final double share;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const Offset center = Offset(14, 14);
    const double radius = 11.5;
    final Paint base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = track;
    canvas.drawCircle(center, radius, base);
    if (share <= 0) return;
    final Paint done = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.butt
      ..color = fill;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * share,
      false,
      done,
    );
  }

  @override
  bool shouldRepaint(covariant _HabitRingPainter old) =>
      old.share != share || old.track != track || old.fill != fill;
}

/// Calendar page mark for an event. Not tappable.
class EventKindMark extends StatelessWidget {
  const EventKindMark({super.key, required this.color, this.faded = false});

  final Color color;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final Widget mark = SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Opacity(
          opacity: faded ? 0.5 : 1.0,
          child: CustomPaint(
            size: const Size(26, 26),
            painter: _EventPainter(color: color),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: 'Event',
      image: true,
      child: ExcludeSemantics(child: mark),
    );
  }
}

class _EventPainter extends CustomPainter {
  const _EventPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect page = RRect.fromRectAndRadius(
      const Rect.fromLTWH(2, 4, 22, 20),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      page,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    final Paint bump = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(8.5, 2), const Offset(8.5, 6), bump);
    canvas.drawLine(const Offset(17.5, 2), const Offset(17.5, 6), bump);
    canvas.drawLine(
      const Offset(6, 11),
      const Offset(20, 11),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _EventPainter old) => old.color != color;
}
