import 'package:material_ui/material_ui.dart';

/// Motion tokens from the design.
abstract final class AuroraMotion {
  /// The edge in front of the blob.
  static const Duration leadEdge = Duration(milliseconds: 200);
  static const Curve leadCurve = Cubic(0.3, 0.7, 0.3, 1);

  /// The edge catching up behind it.
  static const Duration trailEdge = Duration(milliseconds: 480);
  static const Curve trailCurve = Cubic(0.3, 0.9, 0.2, 1);

  /// Pages slide in from the side tapped.
  static const Duration pageSlide = Duration(milliseconds: 380);
  static const Curve pageSlideCurve = Cubic(0.2, 0.8, 0.2, 1);
  static const double pageSlideDistance = 36;

  /// Bottom sheets rise from the bottom.
  static const Duration sheet = Duration(milliseconds: 300);
  static const Curve sheetCurve = Cubic(0.2, 0.8, 0.2, 1);

  static const Duration fade = Duration(milliseconds: 200);
  static const Duration color = Duration(milliseconds: 300);
  static const Duration progress = Duration(milliseconds: 400);
  static const Duration press = Duration(milliseconds: 120);
  static const Duration tick = Duration(milliseconds: 250);

  /// True when the system asks for reduced motion.
  static bool reduced(BuildContext context) {
    return MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  }

  /// [duration], or zero when reduced motion is on.
  static Duration maybe(BuildContext context, Duration duration) {
    return reduced(context) ? Duration.zero : duration;
  }
}
