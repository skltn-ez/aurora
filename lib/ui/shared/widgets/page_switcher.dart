import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';

/// Keeps one page visible and slides a newly selected page in from the side
/// that was tapped over 380 ms.
///
/// By default only the selected page is built. With [keepAlive], all
/// [itemCount] pages stay built: hidden pages keep their state, take no taps
/// and are hidden from screen readers.
class AuroraPageSwitcher extends StatefulWidget {
  const AuroraPageSwitcher({
    super.key,
    required this.index,
    required this.itemBuilder,
    this.keepAlive = false,
    this.itemCount = 0,
    this.duration = AuroraMotion.pageSlide,
    this.curve = AuroraMotion.pageSlideCurve,
    this.distance = AuroraMotion.pageSlideDistance,
  }) : assert(!keepAlive || itemCount > 0, 'keep-alive needs itemCount');

  final int index;
  final IndexedWidgetBuilder itemBuilder;

  /// Builds every page and keeps them all alive.
  final bool keepAlive;

  /// How many pages there are. Used by [keepAlive].
  final int itemCount;
  final Duration duration;
  final Curve curve;
  final double distance;

  @override
  State<AuroraPageSwitcher> createState() => _AuroraPageSwitcherState();
}

class _AuroraPageSwitcherState extends State<AuroraPageSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int _direction = 0;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant AuroraPageSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      final int dir = widget.index > oldWidget.index ? 1 : -1;
      if (_reduceMotion) {
        _controller.stop();
        _controller.value = 1;
        _direction = 0;
      } else {
        _direction = dir;
        _controller.duration = widget.duration;
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _single(BuildContext context) => KeyedSubtree(
    key: ValueKey<int>(widget.index),
    child: Builder(
      builder: (BuildContext context) =>
          widget.itemBuilder(context, widget.index),
    ),
  );

  /// Every page built; only the selected one is shown, animated and active.
  Widget _kept(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      for (int i = 0; i < widget.itemCount; i++)
        Offstage(
          offstage: i != widget.index,
          child: TickerMode(
            enabled: i == widget.index,
            child: KeyedSubtree(
              key: ValueKey<int>(i),
              child: Builder(
                builder: (BuildContext context) =>
                    widget.itemBuilder(context, i),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    _reduceMotion = AuroraMotion.reduced(context);
    final Widget child = widget.keepAlive ? _kept(context) : _single(context);
    if (_reduceMotion) {
      return child;
    }
    return AnimatedBuilder(
      animation: _controller,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final double t = widget.curve.transform(_controller.value);
        final double dx = _direction * widget.distance * (1 - t);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
    );
  }
}
