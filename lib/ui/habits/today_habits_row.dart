/// The side-by-side habit row on Today: tiles in a horizontal scroller.
/// A finger scrolls natively; a mouse drags after a 6px pull, as the design.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_sheet.dart';
import 'habit_view.dart';

/// Today's habits as a sideways-scrolling row of small tiles.
class TodayHabitRow extends StatefulWidget {
  const TodayHabitRow({super.key, required this.habits, required this.onTap});

  /// Habits planned for today, in list order.
  final List<HabitVm> habits;

  /// The tile tap: quick tap or open, as [habitTap] decides.
  final ValueChanged<HabitVm> onTap;

  @override
  State<TodayHabitRow> createState() => _TodayHabitRowState();
}

class _TodayHabitRowState extends State<TodayHabitRow> {
  final ScrollController _scroll = ScrollController();
  int? _pointer;
  double _startX = 0;
  double _from = 0;
  bool _dragging = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse ||
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    _pointer = event.pointer;
    _startX = event.localPosition.dx;
    _from = _scroll.hasClients ? _scroll.offset : 0;
    _dragging = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    if (event.buttons & kPrimaryButton == 0) {
      _pointer = null;
      return;
    }
    final double dx = event.localPosition.dx - _startX;
    if (!_dragging) {
      if (dx.abs() < 6) return;
      _dragging = true;
    }
    if (_scroll.hasClients) {
      final double max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((_from - dx).clamp(0.0, max < 0 ? 0.0 : max));
    }
  }

  void _onPointerUp(PointerEvent event) {
    if (_pointer == event.pointer) _pointer = null;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerUp,
      child: SizedBox(
        height: 96,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < widget.habits.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                _HabitTile(
                  vm: widget.habits[i],
                  onTap: () => widget.onTap(widget.habits[i]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One 104x96 tile: name on top, short value below, progress rising from
/// the bottom edge.
class _HabitTile extends StatelessWidget {
  const _HabitTile({required this.vm, required this.onTap});

  final HabitVm vm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool full = vm.full;
    final Color ink = full ? c.white : c.ink;
    final Color valueInk = full
        ? c.white
        : vm.overLimit
        ? c.red
        : ink;
    return Semantics(
      button: true,
      label: habitTapLabel(vm),
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 104,
          height: 96,
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r20),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: vm.share),
                  duration: AuroraMotion.maybe(
                    context,
                    const Duration(milliseconds: 350),
                  ),
                  builder: (BuildContext context, double share, Widget? child) {
                    return SizedBox(height: 96 * share, child: child);
                  },
                  child: AnimatedContainer(
                    duration: AuroraMotion.maybe(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    color: full
                        ? c.green
                        : vm.overLimit
                        ? c.redsoft
                        : c.pale,
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        vm.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.text.body15.copyWith(
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      Text(
                        vm.shortText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.text.body15.copyWith(
                          fontSize: 14,
                          color: valueInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
