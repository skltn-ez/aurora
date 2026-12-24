import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import '../fonts.dart';
import 'pressable.dart';

/// A pill toast with an optional action such as Undo.
class AuroraToast extends StatelessWidget {
  const AuroraToast({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.backgroundColor,
    this.foregroundColor,
    this.actionColor,
    this.semanticLabel,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? actionColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color background = backgroundColor ?? c.pill;
    final Color foreground = foregroundColor ?? c.onpill;
    final Color action = actionColor ?? c.undo;
    final Duration duration = AuroraMotion.maybe(context, AuroraMotion.fade);

    final Widget content = Semantics(
      container: true,
      liveRegion: true,
      label: semanticLabel,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            key: const ValueKey<String>('aurora-toast-surface'),
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.fromLTRB(22, 6, 8, 6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(theme.radii.r28),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: actionLabel == null ? 6 : 0,
                      top: actionLabel == null ? 6 : 0,
                    ),
                    child: Text(
                      message,
                      style: auroraSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
                if (actionLabel != null)
                  AuroraPressable(
                    onTap: onAction,
                    semanticLabel: actionLabel,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 48,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            actionLabel!,
                            style: theme.text.link.copyWith(color: action),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 14),
              ],
            ),
          ),
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      builder: (BuildContext context, double value, Widget? child) {
        return Opacity(opacity: value, child: child);
      },
      child: content,
    );
  }
}
