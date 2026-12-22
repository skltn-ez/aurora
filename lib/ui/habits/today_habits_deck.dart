/// The stacked habit deck on Today: the top card follows the finger, a long
/// enough swipe sends it to the back, and dots jump straight to a habit.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_view.dart';
import 'today_habits_deck_face.dart';

/// The swipeable stack of today's habits.
class TodayHabitDeck extends StatefulWidget {
  const TodayHabitDeck({
    super.key,
    required this.habits,
    required this.onTap,
    required this.onOpen,
  });

  /// Habits planned for today, in list order.
  final List<HabitVm> habits;

  /// The round button: quick tap or open, as [habitTap] decides.
  final ValueChanged<HabitVm> onTap;

  /// The card body: always opens the habit sheet.
  final ValueChanged<HabitVm> onOpen;

  @override
  State<TodayHabitDeck> createState() => _TodayHabitDeckState();
}

class _TodayHabitDeckState extends State<TodayHabitDeck> {
  String? _topId;
  double _drag = 0;
  int _fly = 0;
  int? _pointer;
  Offset _start = Offset.zero;
  bool _swiped = false;
  bool _suppressTap = false;
  Timer? _flyTimer;

  static const Duration _flyDuration = Duration(milliseconds: 220);
  static const Curve _ease = Cubic(0.2, 0.8, 0.2, 1);

  @override
  void dispose() {
    _flyTimer?.cancel();
    super.dispose();
  }

  int _topIndex(List<HabitVm> habits) {
    if (_topId == null) return 0;
    final int index = habits.indexWhere((HabitVm vm) => vm.id == _topId);
    return index < 0 ? 0 : index;
  }

  void _showHabit(String id) {
    _flyTimer?.cancel();
    setState(() {
      _topId = id;
      _drag = 0;
      _fly = 0;
      _pointer = null;
      _swiped = false;
    });
  }

  void _commitFly(String id) {
    _flyTimer = null;
    if (!mounted) return;
    setState(() {
      _topId = id;
      _drag = 0;
      _fly = 0;
    });
  }

  void _startFly(int to) {
    final List<HabitVm> habits = widget.habits;
    final int topAt = _topIndex(habits);
    final String next = habits[(topAt - to + habits.length) % habits.length].id;
    _suppressTap = true;
    setState(() => _fly = to);
    final Duration duration = AuroraMotion.maybe(context, _flyDuration);
    if (duration == Duration.zero) {
      _commitFly(next);
    } else {
      _flyTimer?.cancel();
      _flyTimer = Timer(duration, () => _commitFly(next));
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_fly != 0) return;
    _pointer = event.pointer;
    _start = event.localPosition;
    _swiped = false;
    _suppressTap = false;
    _drag = 0;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_pointer != event.pointer || _fly != 0) return;
    final double dx = event.localPosition.dx - _start.dx;
    final double dy = event.localPosition.dy - _start.dy;
    if (!_swiped) {
      if (dx.abs() < 8 || dx.abs() < dy.abs()) return;
      _swiped = true;
    }
    setState(() => _drag = dx);
  }

  void _onPointerUp(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    if (!_swiped) return;
    final int to = _drag > 0 ? 1 : -1;
    final int size = widget.habits.length;
    _suppressTap = true;
    if (event is PointerCancelEvent || size < 2 || _drag.abs() < 60) {
      setState(() => _drag = 0);
    } else {
      _startFly(to);
    }
  }

  void _tap(HabitVm vm) {
    if (_suppressTap) return;
    widget.onTap(vm);
  }

  void _open(HabitVm vm) {
    if (_suppressTap) return;
    widget.onOpen(vm);
  }

  @override
  Widget build(BuildContext context) {
    final List<HabitVm> habits = widget.habits;
    final int size = habits.length;
    if (size == 0) return const SizedBox.shrink();
    final int topAt = _topIndex(habits);
    final int way = _fly != 0
        ? _fly
        : _drag > 0
        ? 1
        : _drag < 0
        ? -1
        : 0;
    final double gone = _fly != 0 ? 1 : math.min(1, _drag.abs() / 180);
    final bool dragging = _pointer != null && _swiped && _fly == 0;

    final List<({int i, int back, HabitVm vm})> order =
        <({int i, int back, HabitVm vm})>[];
    for (int i = 0; i < size; i++) {
      final int back = way > 0
          ? (topAt - i + size) % size
          : (i - topAt + size) % size;
      order.add((i: i, back: back, vm: habits[i]));
    }
    order.sort((a, b) => b.back.compareTo(a.back));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRect(
          child: SizedBox(
            height: habitDeckCardHeight(context) + 20,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerUp,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  for (final ({int i, int back, HabitVm vm}) entry in order)
                    _DeckCard(
                      key: ValueKey<String>('deck-${entry.vm.id}'),
                      vm: entry.vm,
                      isTop: entry.back == 0,
                      back: entry.back,
                      gone: gone,
                      offset: _fly != 0
                          ? _fly * 400.0
                          : size > 1
                          ? _drag
                          : _drag / 4,
                      animate: !dragging,
                      flying: _fly != 0,
                      onTap: () => _tap(entry.vm),
                      onOpen: () => _open(entry.vm),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (size > 1) _dots(habits, topAt),
      ],
    );
  }

  Widget _dots(List<HabitVm> habits, int topAt) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Duration duration = AuroraMotion.maybe(context, AuroraMotion.color);
    return SizedBox(
      height: 44,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < habits.length; i++)
              _dotButton(habits[i], i == topAt, duration, c),
          ],
        ),
      ),
    );
  }

  Widget _dotButton(HabitVm vm, bool isTop, Duration duration, AuroraColors c) {
    final double width = isTop ? 22 : 8;
    final Color color = isTop
        ? c.ink
        : vm.full
        ? c.green
        : c.line;
    return Semantics(
      button: true,
      selected: isTop,
      label: 'Show ${vm.name}',
      onTap: () => _showHabit(vm.id),
      child: GestureDetector(
        onTap: () => _showHabit(vm.id),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: math.max(48, width + 8),
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              width: width,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One card in the deck. The top card slides and tilts with the finger; the
/// cards behind rise and scale as [gone] goes 0 -> 1.
class _DeckCard extends StatelessWidget {
  const _DeckCard({
    super.key,
    required this.vm,
    required this.isTop,
    required this.back,
    required this.gone,
    required this.offset,
    required this.animate,
    required this.flying,
    required this.onTap,
    required this.onOpen,
  });

  final HabitVm vm;
  final bool isTop;
  final int back;
  final double gone;
  final double offset;
  final bool animate;
  final bool flying;
  final VoidCallback onTap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final Widget face = HabitDeckFace(vm: vm, onTap: onTap, onOpen: onOpen);
    final Widget moved;
    if (isTop) {
      final Duration duration = !animate
          ? Duration.zero
          : AuroraMotion.maybe(
              context,
              flying
                  ? const Duration(milliseconds: 220)
                  : const Duration(milliseconds: 300),
            );
      moved = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: offset),
        duration: duration,
        curve: _TodayHabitDeckState._ease,
        builder: (BuildContext context, double x, Widget? child) {
          return Transform.translate(
            offset: Offset(x, 0),
            child: Transform.rotate(angle: x * math.pi / 7200, child: child),
          );
        },
        child: face,
      );
    } else {
      final Duration duration = !animate
          ? Duration.zero
          : AuroraMotion.maybe(context, const Duration(milliseconds: 300));
      moved = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: gone),
        duration: duration,
        curve: _TodayHabitDeckState._ease,
        builder: (BuildContext context, double g, Widget? child) {
          final double deep = math.min(2.0, back - g);
          final double seen = back - g > 2 ? 0 : 1;
          return Opacity(
            opacity: seen,
            child: Transform.translate(
              offset: Offset(0, deep * 9),
              child: Transform.scale(scale: 1 - deep * 0.06, child: child),
            ),
          );
        },
        child: face,
      );
    }
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: habitDeckCardHeight(context),
      child: IgnorePointer(
        ignoring: !isTop,
        child: ExcludeSemantics(excluding: !isTop, child: moved),
      ),
    );
  }
}
