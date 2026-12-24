/// Shared building blocks for the task, event and plan bottom sheets:
/// the guarded close pattern, a close button and sheet section widgets.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// Saves through [onClose] before the sheet pops, for both the close button
/// and system back / outside taps, so a half-edited sheet never silently
/// loses work.
class SheetCloseController {
  _SheetPopGuardState? _state;

  void _attach(_SheetPopGuardState state) => _state = state;

  void _detach(_SheetPopGuardState state) {
    if (identical(_state, state)) _state = null;
  }

  /// Runs the guard's save, then pops the sheet unless it vetoes.
  Future<void> close() => _state?._close() ?? Future<void>.value();
}

class SheetPopGuard extends StatefulWidget {
  const SheetPopGuard({
    super.key,
    required this.controller,
    required this.onClose,
    required this.child,
  });

  final SheetCloseController controller;

  /// Returns true when the sheet may close. Return false to keep it open
  /// (for example when a required field is empty).
  final Future<bool> Function() onClose;
  final Widget child;

  @override
  State<SheetPopGuard> createState() => _SheetPopGuardState();
}

class _SheetPopGuardState extends State<SheetPopGuard> {
  bool _allowPop = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.controller._attach(this);
  }

  @override
  void dispose() {
    widget.controller._detach(this);
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing || _allowPop) return;
    _closing = true;
    var mayPop = true;
    try {
      mayPop = await widget.onClose();
    } catch (_) {
      mayPop = true;
    } finally {
      _closing = false;
    }
    if (!mounted || !mayPop) return;
    setState(() => _allowPop = true);
    // PopScope's canPop reaches the route on the next frame; popping now
    // would still see the old value and be refused.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _close();
      },
      child: widget.child,
    );
  }
}

/// The 40 px round close button used in every sheet.
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({
    super.key,
    required this.onPressed,
    this.foregroundColor,
  });

  final VoidCallback onPressed;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      button: true,
      label: 'Close',
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
              child: Icon(
                Icons.close,
                size: 18,
                color: foregroundColor ?? c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The muted 15 px label above a sheet section (`Day`, `Repeat`...).
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: theme.text.body15.copyWith(color: c.mute)),
    );
  }
}

/// A 44 px pill choice used for day, repeat and calendar-home pickers.
class SheetChip extends StatelessWidget {
  const SheetChip({
    super.key,
    required this.label,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      toggled: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                label,
                style: theme.text.button15.copyWith(
                  color: selected ? c.onpill : c.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontal scrolling row of [SheetChip]s, like the design's pickers.
class SheetChipRow extends StatelessWidget {
  const SheetChipRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: AuroraHorizontalScroll(
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: <Widget>[
            for (int i = 0; i < children.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  right: i == children.length - 1 ? 0 : 8,
                ),
                child: children[i],
              ),
          ],
        ),
      ),
    );
  }
}
