import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import '../fonts.dart';
import 'pressable.dart';
import 'segmented_options.dart';
import 'stretch_blob.dart';

/// Equal-width segmented tabs with the same stretching blob as the dock.
///
/// Used by the Insights metric picker (Tasks, Habits, Calories, Money).
class AuroraSegmentedControl<T> extends StatelessWidget {
  const AuroraSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<AuroraSegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return const SizedBox.shrink();
    }
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    int selectedIndex = options.indexWhere(
      (AuroraSegmentedOption<T> o) => o.value == selected,
    );
    if (selectedIndex < 0) {
      selectedIndex = 0;
    }
    final Duration colorDuration = AuroraMotion.maybe(
      context,
      AuroraMotion.color,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(theme.radii.r24),
      ),
      child: SizedBox(
        height: 48,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: AuroraStretchBlob(
                  count: options.length,
                  selectedIndex: selectedIndex,
                  inset: 2,
                  color: c.pill,
                  radius: theme.radii.r22,
                  shadow: false,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < options.length; i++)
                    Expanded(
                      child: _Segment<T>(
                        option: options[i],
                        on: i == selectedIndex,
                        onTap: () => onSelected(options[i].value),
                        colorDuration: colorDuration,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.option,
    required this.on,
    required this.onTap,
    required this.colorDuration,
  });

  final AuroraSegmentedOption<T> option;
  final bool on;
  final VoidCallback onTap;
  final Duration colorDuration;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: option.semanticLabel ?? option.label,
      toggled: on,
      child: SizedBox(
        height: 48,
        width: double.infinity,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: colorDuration,
                style: auroraSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: on ? c.onpill : c.mid,
                ),
                child: Text(option.label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
