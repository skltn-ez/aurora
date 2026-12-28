/// The cards on the Food page: calories against the goal with the per-meal
/// bar and macro meters, today's meals, and the tip.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'food_format.dart';
import 'food_providers.dart';

/// Calories of one meal bundle: sum of item kcal times servings.
double mealKcal(MealBundle bundle) => bundle.items.fold<double>(
  0,
  (double sum, MealItem item) => sum + item.kcal * item.servings,
);

/// Nutrition totals of one meal bundle, for the sheet's subtitle.
FoodTotals mealTotals(MealBundle bundle) {
  var kcal = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0;
  for (final MealItem item in bundle.items) {
    kcal += item.kcal * item.servings;
    protein += item.proteinG * item.servings;
    carbs += item.carbsG * item.servings;
    fat += item.fatG * item.servings;
  }
  return FoodTotals(kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat);
}

/// The top card: `X kcal left`, the meal bar and the three macro meters.
class FoodSummaryCard extends StatelessWidget {
  const FoodSummaryCard({
    super.key,
    required this.goals,
    required this.totals,
    required this.meals,
  });

  final FoodGoals goals;
  final FoodTotals totals;
  final List<MealBundle> meals;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double eaten = totals.kcal;
    final double kcalLeft = (goals.kcal - eaten) > 0 ? goals.kcal - eaten : 0;
    // Each meal's share is measured against the larger of the goal and what
    // was eaten, like the design's `k / max(GOAL, eaten)` widths.
    final double barTotal = eaten > goals.kcal ? eaten : goals.kcal.toDouble();
    final List<AuroraMealSegment> segments = <AuroraMealSegment>[
      for (final MealBundle bundle in meals)
        if (mealKcal(bundle) > 0)
          AuroraMealSegment(
            value: mealKcal(bundle) / (barTotal <= 0 ? 1 : barTotal),
            color: c.orange,
            semanticLabel:
                '${bundle.meal.mealType.isEmpty ? 'Meal' : bundle.meal.mealType}, '
                '${formatKcal(mealKcal(bundle))} kcal',
          ),
    ];

    Widget macro(String name, double now, int goal, TextScaler scaler) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(name, style: theme.text.body15.copyWith(color: c.mute)),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              // `32 / 120 g` stays on one line: it shrinks to fit rather
              // than breaking before the `g`.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    style: theme.text.body16.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    children: <InlineSpan>[
                      TextSpan(text: formatKcal(now)),
                      TextSpan(
                        text: ' / $goal g',
                        style: TextStyle(
                          color: c.mute2,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                  textScaler: scaler,
                ),
              ),
            ),
            AuroraProgressBar(
              value: goal <= 0 ? 0 : now / goal,
              height: 6,
              color: c.pill,
              trackColor: c.track,
              semanticLabel: '$name progress',
            ),
          ],
        ),
      );
    }

    // All three values share one text scale: the largest at which the widest
    // of them still fits its third of the row.
    TextScaler valueScaler(BuildContext context, double columnWidth) {
      final TextScaler base = MediaQuery.textScalerOf(context);
      final TextStyle style = DefaultTextStyle.of(context).style
          .merge(theme.text.body16.copyWith(fontWeight: FontWeight.w600));
      double widest = 0;
      for (final (double now, int goal) in <(double, int)>[
        (totals.proteinG, goals.proteinG),
        (totals.carbsG, goals.carbsG),
        (totals.fatG, goals.fatG),
      ]) {
        final TextPainter painter = TextPainter(
          text: TextSpan(text: '${formatKcal(now)} / $goal g', style: style),
          textDirection: TextDirection.ltr,
          textScaler: base,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      if (widest <= columnWidth) return base;
      return TextScaler.linear(base.scale(16) / 16 * columnWidth / widest);
    }

    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.all(20),
      child: Semantics(
        container: true,
        label:
            '${formatKcal(kcalLeft)} kcal left. '
            '${formatKcal(eaten)} of your ${formatKcal(goals.kcal)} goal.',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${formatKcal(kcalLeft)} kcal left',
                style: theme.text.stat26.copyWith(color: c.ink),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 18),
                child: Text(
                  '${formatKcal(eaten)} of your ${formatKcal(goals.kcal)} goal',
                  style: theme.text.body16.copyWith(color: c.mute),
                ),
              ),
              AuroraMealBar(
                segments: segments,
                height: 36,
                semanticLabel: 'Meals today',
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final TextScaler scaler = valueScaler(
                    context,
                    (constraints.maxWidth - 32) / 3,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      macro('Protein', totals.proteinG, goals.proteinG, scaler),
                      const SizedBox(width: 16),
                      macro('Carbs', totals.carbsG, goals.carbsG, scaler),
                      const SizedBox(width: 16),
                      macro('Fat', totals.fatG, goals.fatG, scaler),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today's meals, one row each, plus the photograph-lunch button when no
/// lunch is logged.
class FoodMealsCard extends StatelessWidget {
  const FoodMealsCard({
    super.key,
    required this.meals,
    required this.onOpenMeal,
    required this.onOpenPhoto,
    required this.onOpenTalk,
    this.onScanBarcode,
    this.onAddFood,
  });

  final List<MealBundle> meals;
  final ValueChanged<String> onOpenMeal;
  final VoidCallback? onOpenPhoto;
  final VoidCallback? onOpenTalk;

  /// Always offered, even when meals are already logged.
  final VoidCallback? onScanBarcode;

  /// "Add food yourself": type the totals by hand. Always offered when set.
  final VoidCallback? onAddFood;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool laptop = LaptopLayout.of(context);
    final bool noLunch = !meals.any(
      (MealBundle bundle) => bundle.meal.mealType == 'Lunch',
    );
    final bool showPhoto = noLunch && onOpenPhoto != null;
    final bool showScan = onScanBarcode != null;

    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Meals', style: theme.text.title18.copyWith(color: c.ink)),
          if (meals.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Text(
                'Nothing logged yet.',
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ),
          for (final MealBundle bundle in meals)
            _MealRow(bundle: bundle, onTap: () => onOpenMeal(bundle.meal.id)),
          if (showPhoto || showScan)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (showPhoto)
                    Expanded(
                      child: AuroraPillButton(
                        label: laptop
                            ? 'Add a photo of lunch'
                            : 'Photograph lunch',
                        minHeight: 54,
                        expanded: true,
                        icon: Icon(Icons.photo_camera_outlined, size: 22),
                        onPressed: onOpenPhoto,
                      ),
                    ),
                  if (showPhoto && showScan) const SizedBox(width: 8),
                  if (showScan)
                    Expanded(
                      child: AuroraPillButton(
                        label: laptop
                            ? 'Type a barcode number'
                            : 'Scan barcode',
                        kind: AuroraPillButtonKind.soft,
                        minHeight: 54,
                        expanded: true,
                        icon: Icon(
                          laptop
                              ? Icons.keyboard_outlined
                              : Icons.qr_code_scanner,
                          size: 22,
                        ),
                        onPressed: onScanBarcode,
                      ),
                    ),
                ],
              ),
            ),
          if (onAddFood != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: AuroraPillButton(
                label: 'Add food yourself',
                kind: AuroraPillButtonKind.soft,
                minHeight: 54,
                expanded: true,
                icon: const Icon(Icons.edit_outlined, size: 22),
                onPressed: onAddFood,
              ),
            ),
          if (meals.isEmpty && onOpenTalk != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: AuroraPillButton(
                label: 'Tell Aurora what you ate',
                kind: AuroraPillButtonKind.soft,
                minHeight: 54,
                expanded: true,
                onPressed: onOpenTalk,
              ),
            ),
        ],
      ),
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow({required this.bundle, required this.onTap});

  final MealBundle bundle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Meal meal = bundle.meal;
    final bool titledByNote = meal.mealType.isEmpty && meal.note.isNotEmpty;
    final String title = meal.mealType.isNotEmpty
        ? meal.mealType
        : (titledByNote ? meal.note : 'Meal');
    final String itemNames = bundle.items
        .map((MealItem item) => item.name)
        .join(', ');
    final String what = itemNames.isNotEmpty
        ? itemNames
        : titledByNote || meal.note.isEmpty
        ? 'No items'
        : meal.note;
    final double kcal = mealKcal(bundle);
    final String kcalText = formatKcal(kcal);

    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$title, $what, $kcalText kcal',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Row(
          children: <Widget>[
            // The design's peach tile with the fork-and-knife glyph. Meals
            // have no photo column, so every row uses the fallback icon.
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: c.peach,
                borderRadius: BorderRadius.circular(theme.radii.r16),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.flatware,
                size: 24,
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFFFFC183)
                    : const Color(0xFF8A4500),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.text.body16.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    what,
                    style: theme.text.body15.copyWith(color: c.mute2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // The kcal number stays on one line at the row's right edge, as
            // the design has it; a long item list gives way above it instead.
            Text(
              kcalText,
              maxLines: 1,
              textAlign: TextAlign.right,
              style: theme.text.body16.copyWith(
                color: c.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one tip the page may show: an open food suggestion, when tips are on.
class FoodTipCard extends StatelessWidget {
  const FoodTipCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: theme.colors.blue,
        borderRadius: BorderRadius.circular(theme.radii.r24),
      ),
      child: Text(
        text,
        style: theme.text.body16.copyWith(color: theme.colors.ink),
      ),
    );
  }
}
