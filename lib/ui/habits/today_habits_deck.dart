/// The stacked habit deck on Today: the top card follows the finger, a long
/// enough swipe sends it to the back, and dots jump straight to a habit.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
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
  Offset _drag = Offset.zero;
  int _fly = 0;
  Offset _flyOffset = Offset.zero;
  bool _dragging = false;
  bool _suppressTap = false;
  Timer? _flyTimer;

  static const Duration _flyDuration = Duration(milliseconds: 220);
  static const double _flyDistance = 400;
  static const Curve _ease = Cubic(0.2, 0.8, 0.2, 1);

  late final _DeckDragRecognizer _dragRecognizer;

  @override
  void initState() {
    super.initState();
    _dragRecognizer = _DeckDragRecognizer(
      canStart: () => _fly == 0 && widget.habits.isNotEmpty,
      onDown: _onDragDown,
      onMove: _onDragMove,
      onEnd: _onDragEnd,
      onCancel: _onDragCancel,
    );
  }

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

  /// Positive goes to the previous habit (right/down), negative to the next
  /// one (left/up). The longer axis decides, with the horizontal axis winning
  /// a tie, so the order behind and the release target agree in every
  /// direction and a vertical drag does not flicker as x crosses zero.
  static int _direction(Offset offset) {
    if (offset == Offset.zero) return 0;
    if (offset.dx.abs() >= offset.dy.abs()) {
      return offset.dx > 0
          ? 1
          : offset.dx < 0
          ? -1
          : 0;
    }
    return offset.dy > 0 ? 1 : -1;
  }

  void _showHabit(String id) {
    _flyTimer?.cancel();
    setState(() {
      _topId = id;
      _drag = Offset.zero;
      _fly = 0;
      _flyOffset = Offset.zero;
      _dragging = false;
      _suppressTap = false;
    });
  }

  void _commitFly(String id) {
    _flyTimer = null;
    if (!mounted) return;
    setState(() {
      _topId = id;
      _drag = Offset.zero;
      _fly = 0;
      _flyOffset = Offset.zero;
      _dragging = false;
      _suppressTap = false;
    });
  }

  void _startFly(int to, Offset drag) {
    final List<HabitVm> habits = widget.habits;
    final int topAt = _topIndex(habits);
    final String next = habits[(topAt - to + habits.length) % habits.length].id;
    final Offset target = drag.distance == 0
        ? Offset(_flyDistance * to, 0)
        : drag / drag.distance * _flyDistance;
    _suppressTap = true;
    setState(() {
      _fly = to;
      _flyOffset = target;
    });
    final Duration duration = AuroraMotion.maybe(context, _flyDuration);
    if (duration == Duration.zero) {
      _commitFly(next);
    } else {
      _flyTimer?.cancel();
      _flyTimer = Timer(duration, () => _commitFly(next));
    }
  }

  void _onDragDown() {
    _dragging = false;
    _suppressTap = false;
    _drag = Offset.zero;
  }

  void _onDragMove(Offset offset) {
    setState(() {
      _dragging = true;
      _suppressTap = true;
      _drag = offset;
    });
  }

  void _onDragEnd(Offset offset) {
    if (!_dragging) return;
    _dragging = false;
    _suppressTap = true;
    final int to = _direction(offset);
    final int size = widget.habits.length;
    if (size < 2 || offset.distance < 60 || to == 0) {
      setState(() => _drag = Offset.zero);
    } else {
      _startFly(to, offset);
    }
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _suppressTap = true;
    setState(() => _drag = Offset.zero);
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
    final int way = _fly != 0 ? _fly : _direction(_drag);
    final double gone = _fly != 0 ? 1 : math.min(1, _drag.distance / 180);
    final bool dragging = _dragging && _fly == 0;

    final List<({int i, int back, HabitVm vm})> order =
        <({int i, int back, HabitVm vm})>[];
    for (int i = 0; i < size; i++) {
      final int back = way > 0
          ? (topAt - i + size) % size
          : (i - topAt + size) % size;
      order.add((i: i, back: back, vm: habits[i]));
    }
    order.sort((a, b) => b.back.compareTo(a.back));

    final double deckHeight = habitDeckCardHeight(context) + 20;
    return SizedBox(
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(height: deckHeight),
              if (size > 1) _dots(habits, topAt),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: deckHeight,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: <Type, GestureRecognizerFactory>{
                _DeckDragRecognizer:
                    GestureRecognizerFactoryWithHandlers<_DeckDragRecognizer>(
                      () => _dragRecognizer,
                      (_) {},
                    ),
              },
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
                          ? _flyOffset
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
        ],
      ),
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

/// Claims the pointer after about 8 px of movement in any direction, before
/// the page's vertical scroll recognizer can take it. A tap never claims.
class _DeckDragRecognizer extends OneSequenceGestureRecognizer {
  _DeckDragRecognizer({
    required this.canStart,
    required this.onDown,
    required this.onMove,
    required this.onEnd,
    required this.onCancel,
  });

  static const double _claimDistance = 8;

  final bool Function() canStart;
  final VoidCallback onDown;
  final ValueChanged<Offset> onMove;
  final ValueChanged<Offset> onEnd;
  final VoidCallback onCancel;

  int? _pointer;
  Offset _start = Offset.zero;
  bool _claimed = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null || !canStart()) return;
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    _start = event.localPosition;
    _claimed = false;
    onDown();
  }

  @override
  void handleEvent(PointerEvent event) {
    final int? pointer = _pointer;
    if (pointer == null || event.pointer != pointer) return;
    if (event is PointerMoveEvent) {
      final Offset moved = event.localPosition - _start;
      if (!_claimed) {
        if (moved.distance < _claimDistance) return;
        _claimed = true;
        resolve(GestureDisposition.accepted);
      }
      onMove(moved);
    } else if (event is PointerUpEvent) {
      final Offset moved = event.localPosition - _start;
      if (_claimed) {
        onMove(moved);
        onEnd(moved);
      } else {
        resolve(GestureDisposition.rejected);
      }
      _clear(pointer);
    } else if (event is PointerCancelEvent) {
      if (_claimed) {
        onCancel();
      } else {
        resolve(GestureDisposition.rejected);
      }
      _clear(pointer);
    }
  }

  void _clear(int pointer) {
    _pointer = null;
    _claimed = false;
    stopTrackingPointer(pointer);
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer == _pointer) _claimed = true;
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    _clear(pointer);
  }

  @override
  String get debugDescription => 'habit card drag';

  @override
  void didStopTrackingLastPointer(int pointer) {}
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
  final Offset offset;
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
      moved = TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(begin: Offset.zero, end: offset),
        duration: duration,
        curve: _TodayHabitDeckState._ease,
        builder: (BuildContext context, Offset value, Widget? child) {
          return Transform.translate(
            offset: value,
            child: Transform.rotate(
              angle: value.dx * math.pi / 7200,
              child: child,
            ),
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
