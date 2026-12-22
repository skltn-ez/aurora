import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';

/// The sheet surface: 32 px top corners, scrollable, keyboard safe, and
/// draggable to close through the modal route.
class AuroraBottomSheet extends StatefulWidget {
  const AuroraBottomSheet({
    super.key,
    required this.child,
    this.semanticLabel,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 28),
    this.onDragToClose,
  });

  final Widget child;
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;

  /// Called when the drag strip at the top is pulled down far enough.
  final VoidCallback? onDragToClose;

  @override
  State<AuroraBottomSheet> createState() => _AuroraBottomSheetState();
}

class _AuroraBottomSheetState extends State<AuroraBottomSheet> {
  bool _canScroll = false;
  double _dragDistance = 0;

  void _onDragStart(DragStartDetails details) {
    _dragDistance = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _dragDistance += details.delta.dy;
  }

  void _onDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0;
    if (_dragDistance > 48 || velocity > 700) {
      widget.onDragToClose?.call();
    }
    _dragDistance = 0;
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    const Widget dragStrip = SizedBox(height: 24, width: double.infinity);
    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The top padding doubles as a drag-to-close strip. The modal route
        // also handles dragging the sheet; this strip works even when the
        // content inside is taller than the sheet and has to scroll.
        if (widget.onDragToClose != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onVerticalDragStart: _onDragStart,
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: dragStrip,
          )
        else
          dragStrip,
        Flexible(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (ScrollMetricsNotification notification) {
              final bool can = notification.metrics.maxScrollExtent > 0.5;
              if (can != _canScroll) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() => _canScroll = can);
                  }
                });
              }
              return false;
            },
            child: SingleChildScrollView(
              physics: _canScroll
                  ? const ClampingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ],
    );
    if (widget.semanticLabel != null) {
      content = Semantics(
        container: true,
        explicitChildNodes: true,
        label: widget.semanticLabel,
        child: content,
      );
    }
    return Material(
      color: c.card,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(theme.radii.r32),
      ),
      child: SafeArea(top: false, child: content),
    );
  }
}

/// Shows [AuroraBottomSheet] above the keyboard, with a drag-to-close modal
/// route. When the system asks for reduced motion the sheet appears and
/// disappears without sliding.
Future<T?> showAuroraBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? semanticLabel,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final bool reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  final AnimationStyle style = AnimationStyle(
    duration: reduce ? Duration.zero : AuroraMotion.sheet,
    reverseDuration: reduce ? Duration.zero : AuroraMotion.sheet,
  );
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: false,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.45),
    barrierLabel: 'Close',
    sheetAnimationStyle: style,
    builder: (BuildContext sheetContext) {
      final MediaQueryData mq = MediaQuery.of(sheetContext);
      final Widget sheet = Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double maxHeight = constraints.maxHeight.isFinite
                ? math.max(0.0, constraints.maxHeight) * 0.92
                : double.infinity;
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: AuroraBottomSheet(
                semanticLabel: semanticLabel,
                onDragToClose: enableDrag
                    ? () => Navigator.of(sheetContext).maybePop()
                    : null,
                child: Builder(builder: builder),
              ),
            );
          },
        ),
      );
      return sheet;
    },
  );
}
