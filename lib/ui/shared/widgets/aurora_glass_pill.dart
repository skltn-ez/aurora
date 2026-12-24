import 'dart:ui' show ColorFilter, ImageFilter, MaskFilter;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';

/// A floating translucent pill: blurred, slightly saturated content behind a
/// 50% card tint, with a 1 px inner edge and a soft shadow that paints only
/// outside the pill.
///
/// Wrap a group of pills in a [BackdropGroup] so they share one blur pass.
class AuroraGlassPill extends StatelessWidget {
  const AuroraGlassPill({
    super.key,
    required this.radius,
    required this.padding,
    required this.child,
  });

  final double radius;
  final EdgeInsetsGeometry padding;
  final Widget child;

  // Blur, then raise saturation to 1.5 the way `backdrop-filter: blur(18px)
  // saturate(1.5)` does. The matrix uses the sRGB luminance weights.
  static final ImageFilter _filter = ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      1.3935,
      -0.3575,
      -0.036,
      0,
      0,
      -0.1065,
      1.1425,
      -0.036,
      0,
      0,
      -0.1065,
      -0.3575,
      1.464,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]),
    inner: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
  );

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    final bool highContrast = MediaQuery.highContrastOf(context);
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    final Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: highContrast ? c.card : c.card.withValues(alpha: 0.5),
        borderRadius: borderRadius,
        border: Border.all(color: c.edge, width: 1),
      ),
      child: Padding(padding: padding, child: child),
    );

    return RepaintBoundary(
      child: AuroraPillShadow(
        radius: radius,
        child: highContrast
            ? surface
            : ClipRRect(
                borderRadius: borderRadius,
                child: BackdropFilter.grouped(filter: _filter, child: surface),
              ),
      ),
    );
  }
}

/// Draws a pill's drop shadow only outside its rounded edge, the way a CSS
/// `box-shadow` is clipped to the outside of its box. Painting it behind the
/// translucent glass would let it show through as a dark band.
class AuroraPillShadow extends StatelessWidget {
  const AuroraPillShadow({
    super.key,
    required this.radius,
    required this.child,
  });

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _PillShadowPainter(radius), child: child);
  }
}

class _PillShadowPainter extends CustomPainter {
  const _PillShadowPainter(this.radius);

  final double radius;

  // Flutter's BoxShadow converts blurRadius 20 with radius * 0.57735 + 0.5.
  static const double _sigma = 20 * 0.57735 + 0.5;
  static const Offset _offset = Offset(0, 6);
  static const Color _color = Color.fromRGBO(20, 30, 45, 0.12);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final RRect pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    // Large enough to hold the whole blur without clipping it at the edges.
    final Rect outer = Rect.fromLTRB(
      -_sigma * 3,
      -_sigma * 3,
      size.width + _sigma * 3,
      size.height + _sigma * 3,
    );
    final Path outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(outer),
      Path()..addRRect(pill),
    );
    canvas.save();
    canvas.clipPath(outside);
    final Paint shadow = Paint()
      ..color = _color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _sigma);
    canvas.drawRRect(pill.shift(_offset), shadow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PillShadowPainter oldDelegate) {
    return oldDelegate.radius != radius;
  }
}
