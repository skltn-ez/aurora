import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../aurora_theme.dart';
import 'pressable.dart';

/// One choice in a segmented control or row of segmented options.
@immutable
class AuroraSegmentedOption<T> {
  const AuroraSegmentedOption({
    required this.value,
    required this.label,
    this.semanticLabel,
  });

  final T value;
  final String label;
  final String? semanticLabel;
}

/// A row of rounded choice pills (selected uses the pill colour).
///
/// When [wrap] is false the row scrolls sideways, like the day and repeat
/// pickers in the design.
class AuroraSegmentedOptions<T> extends StatelessWidget {
  const AuroraSegmentedOptions({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.wrap = false,
    this.spacing = 8,
    this.runSpacing = 8,
    this.padding = const EdgeInsets.symmetric(vertical: 2),
  });

  final List<AuroraSegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool wrap;
  final double spacing;
  final double runSpacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<Widget> pills = <Widget>[];
    for (int i = 0; i < options.length; i++) {
      final AuroraSegmentedOption<T> option = options[i];
      final bool on = option.value == selected;
      if (i > 0 && !wrap) {
        pills.add(SizedBox(width: spacing));
      }
      pills.add(
        AuroraPressable(
          onTap: () => onSelected(option.value),
          semanticLabel: option.semanticLabel ?? option.label,
          toggled: on,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: on ? c.pill : c.soft,
              borderRadius: BorderRadius.circular(theme.radii.r22),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(48, 44)),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Text(
                    option.label,
                    textAlign: TextAlign.center,
                    style: theme.text.button15.copyWith(
                      color: on ? c.onpill : c.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (wrap) {
      return Padding(
        padding: padding,
        child: Wrap(spacing: spacing, runSpacing: runSpacing, children: pills),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(mainAxisSize: MainAxisSize.min, children: pills),
    );
  }
}
