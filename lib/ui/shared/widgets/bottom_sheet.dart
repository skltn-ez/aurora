import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import '../laptop.dart';

/// The sheet surface: 32 px top corners, scrollable, keyboard safe, and
/// draggable to close through the modal route.
class AuroraBottomSheet extends StatefulWidget {
  const AuroraBottomSheet({
    super.key,
    required this.child,
    this.semanticLabel,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 28),
    this.onDragToClose,
    this.bodyScrolls = true,
  });

  final Widget child;
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;

  /// Whether the sheet scrolls [child]. When false the child is handed the
  /// padding and scrolls itself.
  final bool bodyScrolls;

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
    final bool laptop = LaptopLayout.of(context);
    const Widget dragStrip = SizedBox(height: 24, width: double.infinity);
    final Widget body = widget.bodyScrolls
        ? Flexible(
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
          )
        : Flexible(
            child: Padding(padding: widget.padding, child: widget.child),
          );
    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The top padding doubles as a drag-to-close strip. The modal route
        // also handles dragging the sheet; this strip works even when the
        // content inside is taller than the sheet and has to scroll.
        if (widget.onDragToClose != null && !laptop)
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
        body,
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
      borderRadius: laptop
          ? BorderRadius.circular(theme.radii.r32)
          : BorderRadius.vertical(top: Radius.circular(theme.radii.r32)),
      child: SafeArea(top: false, child: content),
    );
  }
}

/// The inside of a sheet opened with `bodyScrolls: false`: [header] (the title
/// and the close button) and [footer] (the main button) stay in place while
/// [child] scrolls between them. On a very short screen the footer scrolls
/// with the rest, so the fields keep enough room.
class AuroraSheetBody extends StatefulWidget {
  const AuroraSheetBody({
    super.key,
    required this.header,
    required this.child,
    this.footer,
  });

  final Widget header;
  final Widget child;
  final Widget? footer;

  @override
  State<AuroraSheetBody> createState() => _AuroraSheetBodyState();
}

class _AuroraSheetBodyState extends State<AuroraSheetBody> {
  bool _above = false;
  bool _below = false;

  bool _onMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return false;
    final bool above = metrics.extentBefore > 0.5;
    final bool below = metrics.extentAfter > 0.5;
    if (above != _above || below != _below) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _above = above;
            _below = below;
          });
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final Widget? footer = widget.footer;
    final double room =
        (mq.size.height - mq.viewInsets.bottom) / mq.textScaler.scale(1);
    final bool pinned = footer != null && room > 400;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        widget.header,
        const SizedBox(height: 12),
        _EdgeLine(visible: _above),
        Flexible(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (ScrollMetricsNotification n) =>
                n.depth == 0 && _onMetrics(n.metrics),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (ScrollUpdateNotification n) =>
                  n.depth == 0 && _onMetrics(n.metrics),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    widget.child,
                    if (footer != null && !pinned) ...<Widget>[
                      const SizedBox(height: 16),
                      footer,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (pinned) ...<Widget>[
          _EdgeLine(visible: _below),
          const SizedBox(height: 12),
          footer,
        ],
      ],
    );
  }
}

/// A hairline that shows there is more to scroll. Its height is always kept,
/// so nothing moves when it appears.
class _EdgeLine extends StatelessWidget {
  const _EdgeLine({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    child: ColoredBox(
      color: visible ? Theme.of(context).dividerColor : const Color(0x00000000),
    ),
  );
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
  bool bodyScrolls = true,
}) {
  final bool reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  final bool laptop = LaptopLayout.of(context);
  if (laptop) {
    // On a laptop a sheet is a centred window. Escape and a click outside
    // close it only when dragging would have closed it on the phone.
    final bool canClose = isDismissible && enableDrag;
    final Duration duration = reduce ? Duration.zero : AuroraMotion.fade;
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: canClose,
      barrierLabel: 'Close',
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.45),
      transitionDuration: duration,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            final MediaQueryData mq = MediaQuery.of(dialogContext);
            final double maxHeight = math.max(
              0.0,
              math.min(752.0, mq.size.height - 48.0),
            );
            final double maxWidth = math.max(
              0.0,
              math.min(460.0, mq.size.width - 48.0),
            );
            final Widget window = ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
              child: AuroraBottomSheet(
                semanticLabel: semanticLabel,
                bodyScrolls: bodyScrolls,
                child: Builder(builder: builder),
              ),
            );
            return LaptopLayout(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
                  child: window,
                ),
              ),
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final Animation<double> curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOut,
              reverseCurve: Curves.easeIn,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
                child: child,
              ),
            );
          },
    );
  }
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
                bodyScrolls: bodyScrolls,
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
