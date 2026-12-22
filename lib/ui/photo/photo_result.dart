/// The panel that slides up once a food photo has been read: the name,
/// totals, each part in half-serving steps, the meal slot and the add button.
library;

import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../shared/shared.dart';

/// Formats a servings count: whole numbers without a decimal, halves with
/// one (`1`, `1.5`, `10`).
String formatServings(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(1);
}

/// The found-food panel. Servings edits come back through [onServings].
class PhotoFoodResult extends StatelessWidget {
  const PhotoFoodResult({
    super.key,
    required this.found,
    required this.parts,
    required this.slot,
    required this.onServings,
    required this.onSlot,
    required this.onAdd,
    this.adding = false,
    this.added = false,
  });

  final FoodFound found;

  /// The parts with the servings the user has set so far.
  final List<FoodPart> parts;
  final MealSlot slot;
  final void Function(FoodPart part, double servings) onServings;
  final ValueChanged<MealSlot> onSlot;
  final VoidCallback onAdd;
  final bool adding;
  final bool added;

  static const List<(MealSlot, String)> _slots = <(MealSlot, String)>[
    (MealSlot.breakfast, 'Breakfast'),
    (MealSlot.lunch, 'Lunch'),
    (MealSlot.dinner, 'Dinner'),
    (MealSlot.snack, 'Snack'),
  ];

  static String slotName(MealSlot slot) => switch (slot) {
    MealSlot.breakfast => 'breakfast',
    MealSlot.lunch => 'lunch',
    MealSlot.dinner => 'dinner',
    MealSlot.snack => 'snack',
  };

  double get _kcal =>
      parts.fold<double>(0, (double a, FoodPart p) => a + p.kcal * p.servings);

  double get _protein => parts.fold<double>(
    0,
    (double a, FoodPart p) => a + p.proteinG * p.servings,
  );

  double get _carbs => parts.fold<double>(
    0,
    (double a, FoodPart p) => a + p.carbsG * p.servings,
  );

  double get _fat =>
      parts.fold<double>(0, (double a, FoodPart p) => a + p.fatG * p.servings);

  void _step(FoodPart part, double delta) {
    final double next = (part.servings + delta).clamp(0, 10);
    onServings(part, (next * 2).round() / 2);
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String totals =
        'About ${_protein.round()} g protein, '
        '${_carbs.round()} g carbs, ${_fat.round()} g fat';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(theme.radii.r32),
        ),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          found.name,
                          style: theme.text.title21.copyWith(color: c.ink),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Expanded with ellipsis, so a large text size on a 360 px
                      // screen shortens the figure instead of overflowing.
                      Expanded(
                        child: Text(
                          '${_kcal.round()} kcal',
                          style: theme.text.title21.copyWith(
                            color: c.ink,
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    totals,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                  const SizedBox(height: 8),
                  for (final FoodPart part in parts)
                    _PartRow(part: part, onStep: _step),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final (MealSlot value, String label) in _slots)
                        AuroraChip(
                          label: label,
                          selected: slot == value,
                          onPressed: adding || added
                              ? null
                              : () => onSlot(value),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: AuroraPillButton(
              label: added
                  ? 'Added to ${slotName(slot)}'
                  : adding
                  ? 'Adding…'
                  : 'Add to ${slotName(slot)}',
              expanded: true,
              minHeight: 58,
              onPressed: adding || added ? null : onAdd,
            ),
          ),
        ],
      ),
    );
  }
}

class _PartRow extends StatelessWidget {
  const _PartRow({required this.part, required this.onStep});

  final FoodPart part;
  final void Function(FoodPart part, double delta) onStep;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int kcal = (part.kcal * part.servings).round();
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  part.name,
                  style: theme.text.body16.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$kcal kcal',
                  style: theme.text.body15.copyWith(color: c.mute2),
                ),
              ],
            ),
          ),
          _StepButton(
            icon: Icons.remove,
            label: 'Less, servings of ${part.name}',
            onTap: part.servings <= 0 ? null : () => onStep(part, -0.5),
          ),
          SizedBox(
            width: 76,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  formatServings(part.servings),
                  style: theme.text.body15Semi.copyWith(color: c.ink),
                  textAlign: TextAlign.center,
                ),
                if (part.amount.isNotEmpty)
                  Text(
                    part.amount,
                    style: theme.text.body14.copyWith(color: c.mute2),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          _StepButton(
            icon: Icons.add,
            label: 'More, servings of ${part.name}',
            onTap: part.servings >= 10 ? null : () => onStep(part, 0.5),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      enabled: onTap != null,
      semanticLabel: label,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(icon, size: 16, color: onTap == null ? c.mute3 : c.ink),
      ),
    );
  }
}
