/// The checklist, tick box and streak grid used inside the habit sheet.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_view.dart';

/// One routine step: a tick box and its text. Tapping flips it for today.
class HabitStepRow extends StatelessWidget {
  const HabitStepRow({
    super.key,
    required this.body,
    required this.done,
    required this.onTap,
  });

  final String body;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: body,
      toggled: done,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Row(
          children: <Widget>[
            HabitTickBox(done: done, color: c.green),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                body,
                style: theme.text.body16.copyWith(
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 26 px tick box used by routine steps: green when done, hairline when
/// not, with the tick drawing itself in.
class HabitTickBox extends StatelessWidget {
  const HabitTickBox({super.key, required this.done, required this.color});

  final bool done;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 18, end: done ? 0 : 18),
      duration: AuroraMotion.maybe(context, AuroraMotion.tick),
      builder: (context, offset, _) => CustomPaint(
        size: const Size(26, 26),
        painter: _HabitTickPainter(
          done: done,
          tickOffset: offset,
          fill: color,
          edge: done ? color : theme.boxEdge,
          tick: theme.colors.white,
        ),
      ),
    );
  }
}

class _HabitTickPainter extends CustomPainter {
  const _HabitTickPainter({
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
  bool shouldRepaint(covariant _HabitTickPainter old) =>
      old.done != done ||
      old.tickOffset != tickOffset ||
      old.fill != fill ||
      old.edge != edge ||
      old.tick != tick;
}

/// The streak label and "Last 4 weeks" grid at the foot of the habit sheet.
class HabitStreakCard extends StatelessWidget {
  const HabitStreakCard({super.key, required this.vm});

  final HabitVm vm;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<HabitDayView> cells = vm.gridCells;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(theme.radii.r22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Flexible(
                child: Text(
                  vm.streakText,
                  style: theme.text.body16.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
              Text(
                'Last 4 weeks',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              for (final String letter in habitWeekLetters)
                Expanded(
                  child: Text(
                    letter,
                    textAlign: TextAlign.center,
                    style: theme.text.body14.copyWith(color: c.mute),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          for (int row = 0; row < 4; row++) ...<Widget>[
            if (row > 0) const SizedBox(height: 5),
            Row(
              children: <Widget>[
                for (int col = 0; col < 7; col++) ...<Widget>[
                  if (col > 0) const SizedBox(width: 5),
                  Expanded(child: _HabitGridCell(day: cells[row * 7 + col])),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One square of the 28-day grid: green when done, ringed when planned and
/// missed or today.
class _HabitGridCell extends StatelessWidget {
  const _HabitGridCell({required this.day});

  final HabitDayView day;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Border? border = switch (day.ring) {
      HabitRing.today => Border.all(color: c.ink, width: 2),
      HabitRing.missed => Border.all(color: c.line, width: 1.5),
      HabitRing.none => null,
    };
    return Container(
      height: 20,
      decoration: BoxDecoration(
        color: day.filled ? c.green : Colors.transparent,
        borderRadius: BorderRadius.circular(theme.radii.r7),
        border: border,
      ),
    );
  }
}
