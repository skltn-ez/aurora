import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';

/// A pill that stretches between equal-width cells.
///
/// The leading edge moves in 200 ms, the trailing edge catches up in 480 ms,
/// matching the design's blob in the dock and the Insights metric picker.
/// A new tap in the middle of an animation starts from wherever the edges
/// currently are.
class AuroraStretchBlob extends StatefulWidget {
  const AuroraStretchBlob({
    super.key,
    required this.count,
    required this.selectedIndex,
    required this.inset,
    required this.color,
    required this.radius,
    this.shadow = true,
  });

  final int count;
  final int selectedIndex;
  final double inset;
  final Color color;
  final double radius;
  final bool shadow;

  /// Key on the painted pill so tests can measure its edges.
  static const Key blobKey = ValueKey<String>('aurora-stretch-blob');

  @override
  State<AuroraStretchBlob> createState() => _AuroraStretchBlobState();
}

class _AuroraStretchBlobState extends State<AuroraStretchBlob>
    with TickerProviderStateMixin {
  late final AnimationController _left;
  late final AnimationController _right;

  double _leftFrom = 0;
  double _leftTo = 0;
  double _rightFrom = 0;
  double _rightTo = 0;
  Curve _leftCurve = AuroraMotion.trailCurve;
  Curve _rightCurve = AuroraMotion.trailCurve;

  bool _initialized = false;
  bool _reduceMotion = false;
  double _lastWidth = 0;
  int _lastCount = 0;
  double _lastInset = 0;

  @override
  void initState() {
    super.initState();
    _left = AnimationController(
      vsync: this,
      duration: AuroraMotion.leadEdge,
      value: 1,
    );
    _right = AnimationController(
      vsync: this,
      duration: AuroraMotion.leadEdge,
      value: 1,
    );
  }

  @override
  void dispose() {
    _left.dispose();
    _right.dispose();
    super.dispose();
  }

  double get _currentLeft =>
      _leftFrom + (_leftTo - _leftFrom) * _leftCurve.transform(_left.value);

  double get _currentRight =>
      _rightFrom +
      (_rightTo - _rightFrom) * _rightCurve.transform(_right.value);

  static double _cellWidth(double width, int count, double inset) {
    if (count <= 0) {
      return 0;
    }
    return math.max(0.0, (width - inset * 2) / count);
  }

  double _leftEdge(int index, double width, int count, double inset) {
    final double cell = _cellWidth(width, count, inset);
    return inset + cell * index;
  }

  double _rightEdge(int index, double width, int count, double inset) {
    final double cell = _cellWidth(width, count, inset);
    return inset + cell * (index + 1);
  }

  @override
  void didUpdateWidget(covariant AuroraStretchBlob oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_initialized || _lastWidth <= 0) {
      return;
    }
    if (widget.count != oldWidget.count ||
        widget.inset != oldWidget.inset ||
        widget.selectedIndex < 0 ||
        widget.selectedIndex >= widget.count) {
      // Geometry changed; the build below snaps to the new geometry.
      _initialized = false;
      return;
    }
    if (widget.selectedIndex == oldWidget.selectedIndex) {
      return;
    }

    final int oldIndex = (oldWidget.selectedIndex.clamp(
      0,
      widget.count - 1,
    )).toInt();
    final double newLeft = _leftEdge(
      widget.selectedIndex,
      _lastWidth,
      widget.count,
      widget.inset,
    );
    final double newRight = _rightEdge(
      widget.selectedIndex,
      _lastWidth,
      widget.count,
      widget.inset,
    );
    final double currentLeft = _currentLeft;
    final double currentRight = _currentRight;

    _left.stop();
    _right.stop();
    _leftFrom = currentLeft;
    _leftTo = newLeft;
    _rightFrom = currentRight;
    _rightTo = newRight;

    if (_reduceMotion) {
      _leftFrom = newLeft;
      _rightFrom = newRight;
      _left.value = 1;
      _right.value = 1;
      return;
    }

    final int direction = widget.selectedIndex > oldIndex ? 1 : -1;
    if (direction > 0) {
      // Moving right: the right edge leads, the left edge trails.
      _rightCurve = AuroraMotion.leadCurve;
      _right.duration = AuroraMotion.leadEdge;
      _leftCurve = AuroraMotion.trailCurve;
      _left.duration = AuroraMotion.trailEdge;
    } else {
      // Moving left: the left edge leads, the right edge trails.
      _leftCurve = AuroraMotion.leadCurve;
      _left.duration = AuroraMotion.leadEdge;
      _rightCurve = AuroraMotion.trailCurve;
      _right.duration = AuroraMotion.trailEdge;
    }
    _left.forward(from: 0);
    _right.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = AuroraMotion.reduced(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0;
        final double height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 0;
        final int safeIndex = widget.count <= 0
            ? 0
            : widget.selectedIndex.clamp(0, widget.count - 1).toInt();
        final double targetLeft = _leftEdge(
          safeIndex,
          width,
          widget.count,
          widget.inset,
        );
        final double targetRight = _rightEdge(
          safeIndex,
          width,
          widget.count,
          widget.inset,
        );

        if (!_initialized ||
            width != _lastWidth ||
            widget.count != _lastCount ||
            widget.inset != _lastInset) {
          _initialized = true;
          _lastWidth = width;
          _lastCount = widget.count;
          _lastInset = widget.inset;
          _left.stop();
          _right.stop();
          _leftFrom = targetLeft;
          _leftTo = targetLeft;
          _rightFrom = targetRight;
          _rightTo = targetRight;
          _left.value = 1;
          _right.value = 1;
        }

        return AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_left, _right]),
          builder: (BuildContext context, Widget? child) {
            final double left = _currentLeft;
            final double right = _currentRight;
            final double blobHeight = math.max(0.0, height - widget.inset * 2);
            return Stack(
              children: <Widget>[
                Positioned(
                  left: left,
                  top: widget.inset,
                  width: math.max(0.0, right - left),
                  height: blobHeight,
                  child: DecoratedBox(
                    key: AuroraStretchBlob.blobKey,
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(widget.radius),
                      boxShadow: widget.shadow
                          ? const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x1F000000),
                                offset: Offset(0, 1),
                                blurRadius: 4,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
