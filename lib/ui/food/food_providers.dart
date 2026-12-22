/// Riverpod providers for the Food page and the meal sheet. Screens read
/// these; they never build a repository.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_providers.dart' show dayKeyProvider;

/// The daily nutrition goals from settings, with the seeded defaults until
/// settings load.
class FoodGoals {
  const FoodGoals({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  final int kcal;
  final int proteinG;
  final int carbsG;
  final int fatG;
}

/// Goals live in settings: kcalGoal, proteinGoalG, carbsGoalG, fatGoalG.
final foodGoalsProvider = Provider<FoodGoals>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  final Map<String, Setting> settings = all ?? const <String, Setting>{};
  return FoodGoals(
    kcal: SettingsRepository.intOf(
      settings,
      SettingKeys.kcalGoal,
      fallback: 2100,
    ),
    proteinG: SettingsRepository.intOf(
      settings,
      SettingKeys.proteinGoalG,
      fallback: 120,
    ),
    carbsG: SettingsRepository.intOf(
      settings,
      SettingKeys.carbsGoalG,
      fallback: 240,
    ),
    fatG: SettingsRepository.intOf(
      settings,
      SettingKeys.fatGoalG,
      fallback: 70,
    ),
  );
});

/// Whether food tips are on (`suggestionsFood`, on by default).
final foodTipsOnProvider = Provider<bool>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  return (all?[SettingKeys.suggestionsFood]?.value ?? 'true') == 'true';
});

/// Today's meals with their items, oldest first. Rebuilds when the day
/// rolls over or the month changes while the app stays open.
final todayMealsProvider = StreamProvider.autoDispose<List<MealBundle>>((ref) {
  ref.watch(dayKeyProvider);
  return ref
      .watch(foodRepositoryProvider)
      .watchMealsOn(ref.watch(appClockProvider).today());
});

/// Today's nutrition totals across all meals.
final todayTotalsProvider = StreamProvider.autoDispose<FoodTotals>((ref) {
  ref.watch(dayKeyProvider);
  return ref
      .watch(foodRepositoryProvider)
      .watchDayTotals(ref.watch(appClockProvider).today());
});

/// Open food suggestions, oldest first. The page shows the first one, and
/// only while food tips are on.
final openFoodSuggestionsProvider =
    StreamProvider.autoDispose<List<Suggestion>>(
      (ref) => ref
          .watch(suggestionRepositoryProvider)
          .watchOpen()
          .map(
            (List<Suggestion> all) =>
                all.where((Suggestion s) => s.kind == 'food').toList(),
          ),
    );

/// One meal with its items, for the meal sheet. The sheet only opens from
/// today's list, so the lookup watches today.
final mealBundleProvider = StreamProvider.autoDispose
    .family<MealBundle?, String>((ref, mealId) {
      ref.watch(dayKeyProvider);
      final String today = ref.watch(appClockProvider).today();
      return ref.watch(foodRepositoryProvider).watchMealsOn(today).map((
        List<MealBundle> meals,
      ) {
        for (final MealBundle bundle in meals) {
          if (bundle.meal.id == mealId) return bundle;
        }
        return null;
      });
    });
