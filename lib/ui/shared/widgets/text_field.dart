import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';

/// A text field matching the design, either as a soft filled pill or plain.
class AuroraTextField extends StatefulWidget {
  const AuroraTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.semanticLabel,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.style,
    this.label,
    this.errorText,
    this.prefix,
    this.suffix,
    this.maxLines = 1,
    this.minLines,
    this.autofocus = false,
    this.enabled = true,
    this.filled = true,
    this.backgroundColor,
    this.borderRadius,
    this.padding,
    this.minHeight = 52,
    this.textAlign = TextAlign.start,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? semanticLabel;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final TextStyle? style;
  final String? label;
  final String? errorText;
  final Widget? prefix;
  final Widget? suffix;
  final int? maxLines;

  /// With [maxLines], lets the field grow from this many lines.
  final int? minLines;
  final bool autofocus;
  final bool enabled;
  final bool filled;
  final Color? backgroundColor;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double minHeight;
  final TextAlign textAlign;

  @override
  State<AuroraTextField> createState() => _AuroraTextFieldState();
}

class _AuroraTextFieldState extends State<AuroraTextField> {
  late FocusNode _focus;
  bool _ownsFocus = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _attach(widget.focusNode);
  }

  void _attach(FocusNode? node) {
    if (node == null) {
      _focus = FocusNode();
      _ownsFocus = true;
    } else {
      _focus = node;
      _ownsFocus = false;
    }
    _focused = _focus.hasFocus;
    _focus.addListener(_onFocusChange);
  }

  void _detach() {
    _focus.removeListener(_onFocusChange);
    if (_ownsFocus) {
      _focus.dispose();
    }
  }

  void _onFocusChange() {
    if (!mounted) {
      return;
    }
    setState(() => _focused = _focus.hasFocus);
  }

  @override
  void didUpdateWidget(covariant AuroraTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      _detach();
      _attach(widget.focusNode);
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextStyle baseStyle = (widget.style ?? theme.text.input17).copyWith(
      color: widget.enabled ? c.ink : c.mute3,
    );
    final Color background =
        widget.backgroundColor ??
        (widget.filled ? c.soft : const Color(0x00000000));
    final double radius = widget.borderRadius ?? theme.radii.r20;
    final EdgeInsetsGeometry padding =
        widget.padding ??
        (widget.filled
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 4)
            : const EdgeInsets.symmetric(horizontal: 4, vertical: 4));
    final Color borderColor = widget.errorText != null
        ? c.red
        : (_focused ? c.actionBlue : const Color(0x00000000));
    final Duration duration = AuroraMotion.maybe(
      context,
      const Duration(milliseconds: 120),
    );

    final Widget field = AnimatedContainer(
      duration: duration,
      constraints: BoxConstraints(minHeight: widget.minHeight),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 3),
      ),
      padding: padding,
      child: Row(
        crossAxisAlignment: widget.maxLines == 1
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: <Widget>[
          if (widget.prefix != null) ...<Widget>[
            widget.prefix!,
            const SizedBox(width: 10),
          ],
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              maxLines: widget.obscureText ? 1 : widget.maxLines,
              minLines: widget.obscureText ? null : widget.minLines,
              autofocus: widget.autofocus,
              textAlign: widget.textAlign,
              style: baseStyle,
              cursorColor: c.actionBlue,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: widget.hintText,
                hintStyle: baseStyle.copyWith(color: c.mute),
                hintMaxLines: widget.maxLines,
              ),
            ),
          ),
          if (widget.suffix != null) ...<Widget>[
            const SizedBox(width: 10),
            widget.suffix!,
          ],
        ],
      ),
    );

    // The box is taller than the line of text in it; a tap anywhere on it
    // starts typing.
    Widget content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: widget.enabled ? _focus.requestFocus : null,
      child: field,
    );
    if (widget.semanticLabel != null) {
      content = Semantics(
        container: true,
        label: widget.semanticLabel,
        textField: true,
        child: content,
      );
    }
    if (widget.label != null || widget.errorText != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (widget.label != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                widget.label!,
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          content,
          if (widget.errorText != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(left: 4, top: 8),
                child: Text(
                  widget.errorText!,
                  style: theme.text.body15.copyWith(color: c.red),
                ),
              ),
            ),
        ],
      );
    }
    return content;
  }
}
