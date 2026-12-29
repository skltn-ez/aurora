/// The rows inside a Settings pane card, matching the design's
/// toggle / step / pick / act row builders in Main.dc.html.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// The card that holds a pane's rows: 8 px vertical padding and 20 px
/// horizontal padding on each row, each row 14 px tall. The card itself
/// does not pad horizontally so pick rows' scroll areas can bleed to the
/// card's edges like the design's `margin: 0 -20px`.
class SettingsRowsCard extends StatelessWidget {
  const SettingsRowsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      radius: 28,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 0),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Shared row frame: label and sub on the left, an optional control on the
/// right, and optional content (pick chips, custom input) below. The label
/// area is padded 20 px like the design's card padding; [below] children
/// span the card's full width, so scroll rows can bleed to the card's edges
/// — pad them yourself when they should not.
class SettingsRowFrame extends StatelessWidget {
  const SettingsRowFrame({
    super.key,
    required this.label,
    this.sub = '',
    this.trailing,
    this.below = const <Widget>[],
    this.removeLabel,
    this.onRemove,
  });

  final String label;
  final String sub;
  final Widget? trailing;
  final List<Widget> below;
  final String? removeLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    // At large text the trailing control cannot sit beside the label without
    // overflowing (its width is not bounded in a Row), so it moves under the
    // label, where it gets the full width.
    final Widget? trail = trailing;
    final bool stackTrailing =
        trail != null && MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        style: theme.text.button17.copyWith(color: c.ink),
                      ),
                      if (sub.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          style: theme.text.body15.copyWith(color: c.mute2),
                        ),
                      ],
                      if (stackTrailing) ...<Widget>[
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerLeft, child: trail),
                      ],
                      if (removeLabel != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AuroraPressable(
                            onTap: onRemove,
                            semanticLabel: removeLabel,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Center(
                                widthFactor: 1,
                                heightFactor: 1,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    removeLabel!,
                                    style: theme.text.body15.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: c.red,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (trail != null && !stackTrailing) ...<Widget>[
                  const SizedBox(width: 10),
                  trail,
                ],
              ],
            ),
          ),
          for (final Widget w in below) ...<Widget>[
            const SizedBox(height: 12),
            w,
          ],
        ],
      ),
    );
  }
}

/// A row with the design's pill switch.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.label,
    this.sub = '',
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String sub;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SettingsRowFrame(
      label: label,
      sub: sub,
      trailing: AuroraSwitch(
        value: value,
        semanticLabel: label,
        onChanged: onChanged,
      ),
    );
  }
}

/// A row with the minus / value / plus stepper.
class SettingsStepperRow extends StatelessWidget {
  const SettingsStepperRow({
    super.key,
    required this.label,
    this.sub = '',
    required this.value,
    required this.onDecrease,
    required this.onIncrease,
    this.onValueTap,
    this.removeLabel,
    this.onRemove,
  });

  final String label;
  final String sub;
  final String value;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;
  final VoidCallback? onValueTap;
  final String? removeLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return SettingsRowFrame(
      label: label,
      sub: sub,
      removeLabel: removeLabel,
      onRemove: onRemove,
      trailing: AuroraStepper(
        value: value,
        semanticLabel: label,
        valueMinWidth: 78,
        onDecrease: onDecrease,
        onIncrease: onIncrease,
        onValueTap: onValueTap,
      ),
    );
  }
}

/// A row whose choice is a row of segmented pills under the label. The
/// pills' scroll area reaches the card's edges like the design's
/// `margin: 0 -20px`, while their padding keeps them aligned with the text.
class SettingsPickRow<T> extends StatelessWidget {
  const SettingsPickRow({
    super.key,
    required this.label,
    this.sub = '',
    required this.options,
    required this.selected,
    required this.onSelected,
    this.wrap = false,
  });

  final String label;
  final String sub;
  final List<AuroraSegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    return SettingsRowFrame(
      label: label,
      sub: sub,
      below: <Widget>[
        AuroraSegmentedOptions<T>(
          options: options,
          selected: selected,
          onSelected: onSelected,
          wrap: wrap,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        ),
      ],
    );
  }
}

/// The small pill button on the right of an act row: soft grey normally,
/// red-soft when [danger].
class _ActButton extends StatelessWidget {
  const _ActButton({
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool enabled = onTap != null;
    return AuroraPressable(
      onTap: onTap,
      enabled: enabled,
      semanticLabel: label,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: danger ? c.redsoft : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.text.body15.copyWith(
            fontWeight: FontWeight.w600,
            color: enabled ? (danger ? c.redink : c.ink) : c.mute3,
          ),
        ),
      ),
    );
  }
}

/// A row with a short action button on the right.
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.label,
    this.sub = '',
    required this.cta,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final String sub;
  final String cta;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return SettingsRowFrame(
      label: label,
      sub: sub,
      trailing: _ActButton(label: cta, onTap: onTap, danger: danger),
    );
  }
}
