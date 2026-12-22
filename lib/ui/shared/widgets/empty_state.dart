import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';

/// Empty-state copy with an optional action.
class AuroraEmptyState extends StatelessWidget {
  const AuroraEmptyState({
    super.key,
    required this.message,
    this.title,
    this.action,
    this.icon,
    this.inCard = true,
    this.padding = const EdgeInsets.all(20),
  });

  final String message;
  final String? title;
  final Widget? action;
  final Widget? icon;
  final bool inCard;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Widget body = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: IconTheme(
                data: IconThemeData(color: c.mid, size: 24),
                child: icon!,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (title != null) ...<Widget>[
            Text(title!, style: theme.text.title18.copyWith(color: c.ink)),
            const SizedBox(height: 4),
          ],
          Text(message, style: theme.text.body16.copyWith(color: c.mute)),
          if (action != null) ...<Widget>[const SizedBox(height: 16), action!],
        ],
      ),
    );
    if (!inCard) {
      return body;
    }
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r28),
      ),
      child: body,
    );
  }
}
