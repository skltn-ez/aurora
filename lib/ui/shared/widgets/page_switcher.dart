import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';

/// Keeps one page visible and slides a newly selected page in from the side
/// that was tapped over 380 ms.
class AuroraPageSwitcher extends StatefulWidget {
  const AuroraPageSwitcher({
    super.key,
    required this.index,
    required this.itemBuilder,
    this.duration = AuroraMotion.pageSlide,
    this.curve = AuroraMotion.pageSlideCurve,
    this.distance = AuroraMotion.pageSlideDistance,
  });

  final int index;
  final IndexedWidgetBuilder itemBuilder;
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

  @override
  Widget build(BuildContext context) {
    _reduceMotion = AuroraMotion.reduced(context);
    final Widget child = KeyedSubtree(
      key: ValueKey<int>(widget.index),
      child: Builder(
        builder: (BuildContext context) =>
            widget.itemBuilder(context, widget.index),
      ),
    );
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
