/// The Food page: calories left against the goal, protein, carbs and fat,
/// today's meals, and the tip when food tips are on and a real open
/// suggestion exists.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_format.dart' show formatLongDay;
import '../money/money_providers.dart' show dayKeyProvider;
import '../shared/shared.dart';
import 'custom_food_sheet.dart';
import 'food_providers.dart';
import 'food_sections.dart';
import 'meal_sheet.dart';

/// Food tab. Leaves room at the bottom for the dock, which the shell draws.
class FoodPage extends ConsumerWidget {
  const FoodPage({
    super.key,
    this.onOpenPhoto,
    this.onOpenTalk,
    this.onScanBarcode,
  });

  /// Opens the photo flow for logging a meal.
  final VoidCallback? onOpenPhoto;

  /// Opens the talk flow, offered when nothing is logged yet.
  final VoidCallback? onOpenTalk;

  /// Opens the barcode scanner. Falls back to the app's route.
  final VoidCallback? onScanBarcode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool laptop = LaptopLayout.of(context);
    final String today =
        ref.watch(dayKeyProvider).value ?? ref.watch(appClockProvider).today();
    final FoodGoals goals = ref.watch(foodGoalsProvider);
    final AsyncValue<FoodTotals> totals = ref.watch(todayTotalsProvider);
    final AsyncValue<List<MealBundle>> meals = ref.watch(todayMealsProvider);
    final AsyncValue<List<Suggestion>> tips = ref.watch(
      openFoodSuggestionsProvider,
    );
    final bool tipsOn = ref.watch(foodTipsOnProvider);

    final List<Widget> children = <Widget>[
      Padding(
        padding: laptop
            ? const EdgeInsets.fromLTRB(6, 0, 6, 18)
            : const EdgeInsets.fromLTRB(6, 0, 6, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AuroraScriptTitle('Food', style: theme.text.script38),
            const SizedBox(height: 4),
            Text(
              formatLongDay(today),
              style: theme.text.body16.copyWith(color: c.mute),
            ),
          ],
        ),
      ),
    ];

    if (totals.hasError) {
      children.add(
        AuroraEmptyState(
          title: "Couldn't load your food",
          message: 'Nothing was changed. Try again in a moment.',
          action: AuroraPillButton(
            label: 'Try again',
            kind: AuroraPillButtonKind.soft,
            onPressed: () => ref.invalidate(todayTotalsProvider),
          ),
        ),
      );
    } else if (!totals.hasValue || !meals.hasValue) {
      children.add(const _Loading());
    } else {
      final FoodTotals t = totals.requireValue;
      final List<MealBundle> list = meals.requireValue;
      final List<Suggestion> openTips = tips.value ?? const <Suggestion>[];

      children.add(FoodSummaryCard(goals: goals, totals: t, meals: list));
      children.add(
        FoodMealsCard(
          meals: list,
          onOpenMeal: (String mealId) => showMealSheet(context, mealId),
          onOpenPhoto: onOpenPhoto,
          onOpenTalk: onOpenTalk,
          onScanBarcode: onScanBarcode ?? () => context.push('/barcode'),
          onAddFood: () => showCustomFoodSheet(context),
        ),
      );
      if (tipsOn && openTips.isNotEmpty) {
        final Suggestion tip = openTips.first;
        children.add(
          FoodTipCard(text: tip.body.isEmpty ? tip.title : tip.body),
        );
      }
      if (meals.hasError) {
        children.add(
          Text(
            "Couldn't load your meals. Try again later.",
            style: theme.text.body14.copyWith(color: c.mute),
          ),
        );
      }
    }

    if (laptop) {
      return Scaffold(
        backgroundColor: c.ground,
        body: AuroraLaptopScroll(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(children.first, wide: true),
            for (int i = 1; i < children.length; i++)
              AuroraColumnSection(children[i]),
          ],
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 12,
        16,
        112 + MediaQuery.paddingOf(context).bottom,
      ),
      children: <Widget>[
        for (int i = 0; i < children.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}
