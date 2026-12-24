/// The four dock pages, each wired to the shell's actions. Pages draw
/// their own room for the dock; they do not draw it.
library;

import 'package:aurora/shell/shell_actions.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Today, with the habits block in its slot.
class TodayTab extends ConsumerWidget {
  const TodayTab({super.key, required this.actions});

  final ShellActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TodayPage(
      onOpenAgenda: actions.openAgenda,
      onOpenHabits: actions.openHabits,
      onOpenSettings: () => actions.openSettings(),
      onOpenCalendars: () => actions.openSettings(pane: 'cal'),
      onOpenFood: () => actions.selectTab(ShellTabIndex.food),
      onOpenMoney: () => actions.selectTab(ShellTabIndex.money),
      onOpenTalk: () => actions.openTalk(),
      onOpenCamera: actions.openPhoto,
      habitsSection: const TodayHabitsContent(),
      onAccept: actions.acceptSuggestion,
    );
  }
}

/// Food.
class FoodTab extends ConsumerWidget {
  const FoodTab({super.key, required this.actions});

  final ShellActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FoodPage(
    onOpenPhoto: actions.openPhoto,
    onOpenTalk: () => actions.openTalk(),
  );
}

/// Money.
class MoneyTab extends ConsumerWidget {
  const MoneyTab({super.key, required this.actions});

  final ShellActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MoneyPage(
    onScanReceipt: actions.scanReceipt,
    onOpenWishlist: actions.openWishlist,
  );
}

/// Insights.
class InsightsTab extends ConsumerWidget {
  const InsightsTab({super.key, required this.actions});

  final ShellActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => InsightsPage(
    onOpenAnalytics: actions.openAnalytics,
    onAccept: actions.acceptSuggestion,
  );
}
