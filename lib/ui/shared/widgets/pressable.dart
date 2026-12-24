import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../laptop.dart';

/// A tap target with the design's subtle press-down scale and semantics.
class AuroraPressable extends StatefulWidget {
  const AuroraPressable({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.semanticHint,
    this.button = true,
    this.selected,
    this.toggled,
    this.enabled = true,
    this.excludeSemantics = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final String? semanticHint;
  final bool button;
  final bool? selected;
  final bool? toggled;
  final bool enabled;
  final bool excludeSemantics;

  @override
  State<AuroraPressable> createState() => _AuroraPressableState();
}

class _AuroraPressableState extends State<AuroraPressable> {
  bool _pressed = false;
  bool _hover = false;
  bool _reduceMotion = false;

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  void _setHover(bool value) {
    if (_hover == value) {
      return;
    }
    setState(() => _hover = value);
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = AuroraMotion.reduced(context);
    final bool active = widget.enabled && widget.onTap != null;
    final bool? semanticsEnabled = widget.button
        ? active
        : (widget.enabled ? (widget.onTap != null ? true : null) : false);
    Widget pressable = GestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.opaque,
      onTap: active ? widget.onTap : null,
      onTapDown: active ? (_) => _setPressed(true) : null,
      onTapUp: active ? (_) => _setPressed(false) : null,
      onTapCancel: active ? () => _setPressed(false) : null,
      child: AnimatedScale(
        scale: _pressed && !_reduceMotion ? 0.96 : 1,
        duration: _reduceMotion ? Duration.zero : AuroraMotion.press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
    if (LaptopLayout.of(context)) {
      final Color hoverColor = Theme.of(context).colorScheme.onSurface
          .withValues(alpha: 0.045);
      pressable = MouseRegion(
        cursor: active ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: active ? (_) => _setHover(true) : null,
        onExit: active ? (_) => _setHover(false) : null,
        child: _hover && active
            ? ColorFiltered(
                colorFilter: ColorFilter.mode(hoverColor, BlendMode.srcATop),
                child: pressable,
              )
            : pressable,
      );
    }
    return Semantics(
      container: true,
      button: widget.button,
      selected: widget.selected,
      toggled: widget.toggled,
      enabled: semanticsEnabled,
      label: widget.semanticLabel,
      hint: widget.semanticHint,
      onTap: active ? widget.onTap : null,
      excludeSemantics:
          widget.excludeSemantics ||
          widget.semanticLabel != null ||
          widget.toggled != null,
      child: pressable,
    );
  }
}
