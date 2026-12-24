/// Building blocks the money sheets share: the title/close header, the red
/// delete link, the category chips, and typed-amount helpers.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// A typed amount as plain major units for the field: 145000 -> `1450`,
/// 145050 -> `1450.50`.
String majorAmountText(int minor) {
  final int major = minor ~/ 100;
  final int rest = minor.abs() % 100;
  return rest == 0 ? '$major' : '$major.${rest.toString().padLeft(2, '0')}';
}

/// The sheet header: a title and the soft-circle close button.
class MoneySheetHeader extends StatelessWidget {
  const MoneySheetHeader({
    super.key,
    required this.title,
    required this.onClose,
  });

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.text.title24.copyWith(color: c.ink),
          ),
        ),
        AuroraIconButton(
          icon: Icon(Icons.close, size: 18, color: c.ink),
          semanticLabel: 'Close',
          onPressed: onClose,
          backgroundColor: c.soft,
          foregroundColor: c.ink,
          iconSize: 18,
          visualSize: 44,
        ),
      ],
    );
  }
}

/// The red text button under a sheet's save button, for Delete.
class MoneySheetDeleteLink extends StatelessWidget {
  const MoneySheetDeleteLink({
    super.key,
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return SizedBox(
      width: double.infinity,
      child: AuroraPressable(
        onTap: onTap,
        semanticLabel: semanticLabel ?? label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(label, style: theme.text.link.copyWith(color: c.red)),
          ),
        ),
      ),
    );
  }
}

/// One category pill in the spend sheet.
class MoneyCategoryChip extends StatelessWidget {
  const MoneyCategoryChip({
    super.key,
    required this.label,
    required this.on,
    this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      toggled: on,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: on ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(
                label,
                style: theme.text.button15.copyWith(
                  color: on ? c.onpill : c.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dashed "Add" chip that opens the new-category sheet.
class MoneyAddCategoryChip extends StatelessWidget {
  const MoneyAddCategoryChip({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: 'Add a category',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(theme.radii.r22),
          border: Border.all(color: c.line, width: 1.5),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.add, size: 16, color: c.ink),
                  const SizedBox(width: 6),
                  Text(
                    'Add',
                    style: theme.text.button15.copyWith(color: c.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
