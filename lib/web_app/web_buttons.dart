/// Small computer-friendly controls with visible hover and keyboard focus.
library;

import 'package:material_ui/material_ui.dart';

import '../ui/settings/settings_icons.dart' show parseSvgPath;
import '../ui/shared/shared.dart';

/// A pill button that shows a focus ring while the keyboard is on it.
class WebPillButton extends StatefulWidget {
  const WebPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.minHeight = 56,
    this.fontSize = 17,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final double minHeight;
  final double fontSize;

  @override
  State<WebPillButton> createState() => _WebPillButtonState();
}

class _WebPillButtonState extends State<WebPillButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool enabled = widget.onPressed != null;
    final Color background = !enabled
        ? c.track
        : widget.primary
        ? c.pill
        : c.soft;
    final Color foreground = !enabled
        ? c.mute3
        : widget.primary
        ? c.onpill
        : c.ink;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (bool value) => setState(() => _focused = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) widget.onPressed!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: MouseRegion(
            cursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: widget.minHeight,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(widget.minHeight / 2),
                border: Border.all(
                  color: _focused ? c.accent : const Color(0x00000000),
                  width: 2,
                ),
              ),
              child: Text(
                widget.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontSize: widget.fontSize,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row in the side menu. Hover fills it with the soft colour and keyboard
/// focus draws a ring inside it.
class WebMenuRow extends StatefulWidget {
  const WebMenuRow({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.showLabel = true,
    this.topGap = 0,
  });

  final String label;
  final String icon;
  final bool selected;
  final VoidCallback? onTap;
  final bool enabled;
  final bool showLabel;
  final double topGap;

  @override
  State<WebMenuRow> createState() => _WebMenuRowState();
}

class _WebMenuRowState extends State<WebMenuRow> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool active = widget.enabled && widget.onTap != null;
    final Color background = widget.selected && active
        ? c.pill
        : _hover && active
        ? c.soft
        : const Color(0x00000000);
    final Color ink = !active
        ? c.mute3.withValues(alpha: 0.55)
        : widget.selected
        ? c.onpill
        : c.ink;
    final Widget row = Semantics(
      button: true,
      selected: widget.selected,
      enabled: active,
      label: widget.showLabel ? null : widget.label,
      onTap: active ? widget.onTap : null,
      child: FocusableActionDetector(
        enabled: active,
        onShowFocusHighlight: (bool value) => setState(() => _focused = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (active) widget.onTap!();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: active ? widget.onTap : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minHeight: 46),
              margin: EdgeInsets.only(top: widget.topGap),
              padding: EdgeInsets.symmetric(
                horizontal: widget.showLabel ? 14 : 0,
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: _focused ? c.accent : const Color(0x00000000),
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisAlignment: widget.showLabel
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(
                      painter: _LineIconPainter(widget.icon, ink),
                    ),
                  ),
                  if (widget.showLabel) ...<Widget>[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.showLabel) return row;
    return Tooltip(message: widget.label, child: row);
  }
}

/// Draws one of the design's 20 by 20 line icons.
class _LineIconPainter extends CustomPainter {
  const _LineIconPainter(this.path, this.color);

  final String path;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final Path p = parseSvgPath(path);
    canvas.save();
    canvas.scale(size.width / 20, size.height / 20);
    canvas.drawPath(p, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LineIconPainter old) =>
      old.path != path || old.color != color;
}
