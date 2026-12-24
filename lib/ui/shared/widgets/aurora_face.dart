import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';

/// The three faces the assistant can wear.
enum AuroraFaceKind {
  dot('dot', 'Dot'),
  smile('smile', 'Smile'),
  pip('pip', 'Pip');

  const AuroraFaceKind(this.id, this.name);

  /// The value stored in the `assistantFace` setting.
  final String id;

  /// The name shown under the face and in the change history.
  final String name;

  /// The face for a stored id. Anything unknown is Smile.
  static AuroraFaceKind fromId(String? id) {
    for (final AuroraFaceKind kind in values) {
      if (kind.id == id) {
        return kind;
      }
    }
    return smile;
  }
}

/// What the assistant is doing, which changes its eyes.
enum AuroraFaceMood { idle, hearing, thinking }

/// Draws the assistant's face, matching the design's inline SVGs at 56 by 56.
///
/// Idle blinks twice every 5.2 seconds and glances aside over 11 seconds. The
/// idle animations run only for the moment of each blink or glance, started by
/// a timer, so nothing repaints while the face is still. [mood] poses settle
/// over 250 ms. With reduced motion the face stays in its still pose and no
/// ticker runs. The face is decorative; the button around it carries the
/// screen reader label.
class AuroraFace extends StatefulWidget {
  const AuroraFace({
    super.key,
    required this.kind,
    required this.size,
    this.mood = AuroraFaceMood.idle,
  });

  final AuroraFaceKind kind;
  final double size;
  final AuroraFaceMood mood;

  @override
  State<AuroraFace> createState() => _AuroraFaceState();
}

class _AuroraFaceState extends State<AuroraFace>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Duration _moodDuration = Duration(milliseconds: 250);
  static const Duration _blinkDuration = Duration(milliseconds: 208);
  static const Duration _glanceDuration = Duration(milliseconds: 3520);
  static const Duration _firstBlink = Duration(milliseconds: 2496);
  static const Duration _secondBlinkGap = Duration(milliseconds: 2444);
  static const Duration _nextBlinkCycle = Duration(milliseconds: 2756);
  static const Duration _firstGlance = Duration(milliseconds: 3300);
  static const Duration _nextGlance = Duration(seconds: 11);
  static const double _blinkMin = 0.08;

  late final AnimationController _blink;
  late final AnimationController _glance;
  late final AnimationController _moodTransition;

  Timer? _blinkTimer;
  Timer? _glanceTimer;
  int _blinkIndex = 0;

  bool _reduceMotion = false;
  bool _visible = true;
  bool _resumed = true;
  bool _dependenciesReady = false;

  _Pose _pose = _Pose.idle;
  _Pose _moodFrom = _Pose.idle;
  _Pose _moodTo = _Pose.idle;

  bool get _canAnimate => !_reduceMotion && _visible && _resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final AppLifecycleState? lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _blink = AnimationController(vsync: this, duration: _blinkDuration)
      ..addListener(_onBlinkTick);
    _glance = AnimationController(vsync: this, duration: _glanceDuration)
      ..addListener(_onGlanceTick);
    _moodTransition = AnimationController(vsync: this, duration: _moodDuration)
      ..addListener(_onMoodTick)
      ..addStatusListener(_onMoodStatus);
    _pose = _moodTo = _targetPose(widget.mood);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = AuroraMotion.reduced(context);
    final bool visible = TickerMode.valuesOf(context).enabled;
    if (_dependenciesReady && reduce == _reduceMotion && visible == _visible) {
      return;
    }
    _dependenciesReady = true;
    _reduceMotion = reduce;
    _visible = visible;
    _syncMotion(rebuild: false);
  }

  @override
  void didUpdateWidget(covariant AuroraFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) _changeMood();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) return;
    _resumed = resumed;
    _syncMotion(rebuild: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _blinkTimer?.cancel();
    _glanceTimer?.cancel();
    _blink.dispose();
    _glance.dispose();
    _moodTransition.dispose();
    super.dispose();
  }

  void _syncMotion({required bool rebuild}) {
    if (_canAnimate) {
      if (widget.mood == AuroraFaceMood.idle) {
        if (!_moodTransition.isAnimating) _startIdleTimers();
        return;
      }
      _stopIdleTimers();
      _moodTransition.stop();
      _stopIdleControllers();
    } else {
      _stopIdleTimers();
      _moodTransition.stop();
      _stopIdleControllers();
    }
    final _Pose target = _targetPose(widget.mood);
    if (rebuild) {
      if (_pose != target) setState(() => _pose = target);
    } else {
      _pose = target;
    }
  }

  void _changeMood() {
    final _Pose target = _targetPose(widget.mood);
    final _Pose from = _pose;
    _stopIdleTimers();
    _moodTransition.stop();
    _blink.stop();
    _glance.stop();
    _blink.value = 0;
    _glance.value = 0;
    if (!_canAnimate || from == target) {
      setState(() => _pose = target);
      if (_canAnimate && widget.mood == AuroraFaceMood.idle) {
        _startIdleTimers();
      }
      return;
    }
    _moodFrom = from;
    _moodTo = target;
    setState(() => _pose = from);
    _moodTransition.forward(from: 0);
  }

  void _startIdleTimers() {
    if (!_canAnimate || widget.mood != AuroraFaceMood.idle) return;
    if (_blinkTimer != null || _glanceTimer != null) return;
    if (_moodTransition.isAnimating) return;
    _blinkIndex = 0;
    _blinkTimer = Timer(_firstBlink, _onBlinkTimer);
    _glanceTimer = Timer(_firstGlance, _onGlanceTimer);
  }

  void _stopIdleTimers() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
    _glanceTimer?.cancel();
    _glanceTimer = null;
  }

  void _stopIdleControllers() {
    if (_blink.isAnimating) _blink.stop();
    if (_glance.isAnimating) _glance.stop();
    if (_blink.value != 0) _blink.value = 0;
    if (_glance.value != 0) _glance.value = 0;
  }

  void _onBlinkTimer() {
    _blinkTimer = null;
    if (!_canAnimate || widget.mood != AuroraFaceMood.idle) return;
    _blink.forward(from: 0);
    _blinkIndex = 1 - _blinkIndex;
    _blinkTimer = Timer(
      _blinkIndex == 1 ? _secondBlinkGap : _nextBlinkCycle,
      _onBlinkTimer,
    );
  }

  void _onGlanceTimer() {
    _glanceTimer = null;
    if (!_canAnimate || widget.mood != AuroraFaceMood.idle) return;
    _glance.forward(from: 0);
    _glanceTimer = Timer(_nextGlance, _onGlanceTimer);
  }

  void _onBlinkTick() {
    if (!mounted) return;
    final double t = _blink.value;
    final double factor = t <= 0.5
        ? 1 - (1 - _blinkMin) * (t / 0.5)
        : _blinkMin + (1 - _blinkMin) * ((t - 0.5) / 0.5);
    setState(() => _pose = _pose.withScaleY(factor));
  }

  void _onGlanceTick() {
    if (!mounted) return;
    final Offset look = _glanceLook(_glance.value);
    setState(() => _pose = _pose.withLook(look));
  }

  void _onMoodTick() {
    if (!mounted) return;
    final double t = Curves.ease.transform(_moodTransition.value);
    setState(() => _pose = _Pose.lerp(_moodFrom, _moodTo, t));
  }

  void _onMoodStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() => _pose = _moodTo);
    if (widget.mood == AuroraFaceMood.idle) _startIdleTimers();
  }

  static Offset _glanceLook(double t) {
    const double leftStart = 5 / 32;
    const double leftEnd = 13 / 32;
    const double rightStart = 18 / 32;
    const double rightEnd = 27 / 32;
    Offset segment(Offset from, Offset to, double a, double b) {
      final double local = ((t - a) / (b - a)).clamp(0.0, 1.0);
      return Offset.lerp(from, to, Curves.easeInOut.transform(local))!;
    }

    if (t <= leftStart) return Offset.zero;
    if (t < leftEnd) {
      return segment(Offset.zero, const Offset(-3, 0), leftStart, leftEnd);
    }
    if (t < rightStart) {
      return segment(
        const Offset(-3, 0),
        const Offset(3, -1),
        leftEnd,
        rightStart,
      );
    }
    if (t < rightEnd) return const Offset(3, -1);
    return segment(const Offset(3, -1), Offset.zero, rightEnd, 1);
  }

  static _Pose _targetPose(AuroraFaceMood mood) {
    return switch (mood) {
      AuroraFaceMood.idle => _Pose.idle,
      AuroraFaceMood.hearing => const _Pose(1.18, 1.18, Offset.zero),
      AuroraFaceMood.thinking => const _Pose(1, 1, Offset(0, -3)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final AuroraColors colors = AuroraTheme.of(context).colors;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _AuroraFacePainter(
            kind: widget.kind,
            colors: colors,
            scaleX: _pose.scaleX,
            scaleY: _pose.scaleY,
            look: _pose.look,
          ),
        ),
      ),
    );
  }
}

class _Pose {
  const _Pose(this.scaleX, this.scaleY, this.look);

  static const _Pose idle = _Pose(1, 1, Offset.zero);

  final double scaleX;
  final double scaleY;
  final Offset look;

  _Pose withScaleY(double value) => _Pose(scaleX, value, look);

  _Pose withLook(Offset value) => _Pose(scaleX, scaleY, value);

  static _Pose lerp(_Pose a, _Pose b, double t) {
    double mix(double x, double y) => x + (y - x) * t;
    return _Pose(
      mix(a.scaleX, b.scaleX),
      mix(a.scaleY, b.scaleY),
      Offset(mix(a.look.dx, b.look.dx), mix(a.look.dy, b.look.dy)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Pose &&
      other.scaleX == scaleX &&
      other.scaleY == scaleY &&
      other.look == look;

  @override
  int get hashCode => Object.hash(scaleX, scaleY, look);
}

class _AuroraFacePainter extends CustomPainter {
  const _AuroraFacePainter({
    required this.kind,
    required this.colors,
    required this.scaleX,
    required this.scaleY,
    required this.look,
  });

  final AuroraFaceKind kind;
  final AuroraColors colors;
  final double scaleX;
  final double scaleY;
  final Offset look;

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = size.shortestSide / 56;
    canvas.save();
    canvas.translate(
      (size.width - 56 * scale) / 2,
      (size.height - 56 * scale) / 2,
    );
    canvas.scale(scale);
    switch (kind) {
      case AuroraFaceKind.dot:
        _paintDot(canvas);
      case AuroraFaceKind.smile:
        _paintSmile(canvas);
      case AuroraFaceKind.pip:
        _paintPip(canvas);
    }
    canvas.restore();
  }

  void _paintDot(Canvas canvas) {
    canvas.drawCircle(const Offset(28, 28), 28, Paint()..color = colors.pill);
    final Paint eye = Paint()..color = colors.onpill;
    _paintEyeRect(canvas, const Rect.fromLTWH(17, 20, 7, 15), eye);
    _paintEyeRect(canvas, const Rect.fromLTWH(32, 20, 7, 15), eye);
  }

  void _paintEyeRect(Canvas canvas, Rect base, Paint paint) {
    canvas.save();
    canvas.translate(base.center.dx + look.dx, base.center.dy + look.dy);
    canvas.scale(scaleX, scaleY);
    canvas.translate(-base.center.dx, -base.center.dy);
    canvas.drawRRect(
      RRect.fromRectAndRadius(base, const Radius.circular(3.5)),
      paint,
    );
    canvas.restore();
  }

  void _paintSmile(Canvas canvas) {
    canvas.drawCircle(const Offset(28, 28), 28, Paint()..color = colors.pill);
    // The blush is the same pink in every look, as on the app icon.
    final Paint cheek = Paint()..color = const Color(0xD9FF8FA6);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(13.5, 33.5),
        width: 8.4,
        height: 5.6,
      ),
      cheek,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(42.5, 33.5),
        width: 8.4,
        height: 5.6,
      ),
      cheek,
    );
    final Paint stroke = Paint()
      ..color = colors.onpill
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final Path mouth = Path()
      ..moveTo(23, 34.5)
      ..quadraticBezierTo(28, 39, 33, 34.5);
    canvas.drawPath(mouth, stroke);
    final Paint eye = Paint()..color = colors.onpill;
    _paintSmileEye(canvas, const Offset(20, 25), eye);
    _paintSmileEye(canvas, const Offset(36, 25), eye);
  }

  void _paintSmileEye(Canvas canvas, Offset center, Paint paint) {
    canvas.save();
    canvas.translate(center.dx + look.dx, center.dy + look.dy);
    canvas.scale(scaleX, scaleY);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 7, height: 9.6),
      paint,
    );
    canvas.restore();
  }

  void _paintPip(Canvas canvas) {
    final Paint accent = Paint()..color = colors.accent;
    canvas.drawCircle(const Offset(13, 11), 8, accent);
    canvas.drawCircle(const Offset(43, 11), 8, accent);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1, 6, 54, 50),
        const Radius.circular(25),
      ),
      accent,
    );

    // The lid scales both eyes together around the middle of the eye group.
    canvas.save();
    canvas.translate(28, 29);
    canvas.scale(scaleX, scaleY);
    canvas.translate(-28, -29);
    final Paint white = Paint()..color = colors.onpill;
    canvas.drawCircle(const Offset(19, 29), 8, white);
    canvas.drawCircle(const Offset(37, 29), 8, white);
    final Paint pupil = Paint()..color = colors.pill;
    canvas.drawCircle(Offset(19.5 + look.dx, 29.5 + look.dy), 4.2, pupil);
    canvas.drawCircle(Offset(36.5 + look.dx, 29.5 + look.dy), 4.2, pupil);
    canvas.restore();

    final Paint mouth = Paint()
      ..color = colors.onpill
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final Path smile = Path()
      ..moveTo(25, 42)
      ..quadraticBezierTo(28, 44.6, 31, 42);
    canvas.drawPath(smile, mouth);
  }

  @override
  bool shouldRepaint(covariant _AuroraFacePainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.colors != colors ||
        oldDelegate.scaleX != scaleX ||
        oldDelegate.scaleY != scaleY ||
        oldDelegate.look != look;
  }
}
