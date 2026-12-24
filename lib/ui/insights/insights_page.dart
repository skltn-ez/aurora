/// The Insights page: a week of tasks, habits, calories or spending as bars,
/// the plain sentence for the picked day, and Aurora's open suggestions with
/// yes/no answers.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'insights_chart_card.dart';
import 'insights_chart_data.dart';
import 'insights_format.dart';
import 'insights_providers.dart';
import 'suggestion_card.dart';

export 'insights_chart_data.dart' show InsightMetric;

/// The Insights tab. Leaves room at the bottom for the dock, which the shell
/// draws. [onOpenAnalytics] is accepted for the shell to wire up; the design
/// reaches Analytics through Settings. [onAccept] runs the real action behind
/// a suggestion's Yes button (open a plan sheet, apply the change); when it
/// is null the Yes button is hidden because there is nothing real to do.
class InsightsPage extends ConsumerStatefulWidget {
  const InsightsPage({super.key, this.onOpenAnalytics, this.onAccept});

  final VoidCallback? onOpenAnalytics;

  /// What a suggestion's Yes does. The page never marks a suggestion
  /// accepted by itself: [onAccept] owns that write (usually through the
  /// repository, with Undo).
  final void Function(Suggestion suggestion)? onAccept;

  @override
  ConsumerState<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends ConsumerState<InsightsPage> {
  InsightMetric _metric = InsightMetric.tasks;

  /// Picked bar index; null means "the biggest day" until the user picks.
  int? _selected;

  void _onReadError<T>(AsyncValue<T>? _, AsyncValue<T> next) {
    if (!next.hasError) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger != null) {
      showMoneyToast(
        messenger,
        "Couldn't load insights. Try again.",
        laptop: LaptopLayout.of(context),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<TaskOccurrence>>>(
      weekTaskOccurrencesProvider,
      _onReadError,
    );
    ref.listen<AsyncValue<HabitWeek>>(habitWeekProvider, _onReadError);
    ref.listen<AsyncValue<List<DayAmount>>>(weekKcalProvider, _onReadError);
    ref.listen<AsyncValue<List<DayAmount>>>(weekSpendProvider, _onReadError);
    ref.listen<AsyncValue<List<Suggestion>>>(
      insightSuggestionsProvider,
      _onReadError,
    );

    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool laptop = LaptopLayout.of(context);
    final InsightWeek week = ref.watch(insightWeekProvider);
    final AsyncValue<List<TaskOccurrence>> tasks = ref.watch(
      weekTaskOccurrencesProvider,
    );
    final AsyncValue<HabitWeek> habits = ref.watch(habitWeekProvider);
    final AsyncValue<List<DayAmount>> kcal = ref.watch(weekKcalProvider);
    final AsyncValue<List<DayAmount>> spend = ref.watch(weekSpendProvider);
    final AsyncValue<List<Suggestion>> suggestions = ref.watch(
      insightSuggestionsProvider,
    );
    final bool tipsOn = ref.watch(insightTipsOnProvider);
    final int kcalGoal = ref.watch(insightKcalGoalProvider);
    final String currency = ref.watch(insightCurrencyProvider);

    final List<TaskOccurrence>? occs = tasks.value;
    final HabitWeek? habitWeek = habits.value;
    final List<DayAmount>? kcalDays = kcal.value;
    final List<DayAmount>? spendDays = spend.value;
    final bool ready =
        occs != null &&
        habitWeek != null &&
        kcalDays != null &&
        spendDays != null;
    final bool failed =
        tasks.hasError || habits.hasError || kcal.hasError || spend.hasError;

    final List<Widget> children = <Widget>[
      Padding(
        padding: laptop
            ? const EdgeInsets.fromLTRB(6, 0, 6, 18)
            : const EdgeInsets.fromLTRB(6, 0, 6, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AuroraScriptTitle('Insights', style: theme.text.script38),
            const SizedBox(height: 4),
            Text(
              insightWeekLabel(week.from, week.to),
              style: theme.text.body16.copyWith(color: c.mute),
            ),
          ],
        ),
      ),
    ];

    if (failed) {
      children.add(
        AuroraEmptyState(
          title: "Couldn't load insights",
          message: 'Nothing was changed. Try again in a moment.',
          action: AuroraPillButton(
            label: 'Try again',
            kind: AuroraPillButtonKind.soft,
            onPressed: () {
              ref.invalidate(weekTaskOccurrencesProvider);
              ref.invalidate(habitWeekProvider);
              ref.invalidate(weekKcalProvider);
              ref.invalidate(weekSpendProvider);
            },
          ),
        ),
      );
    } else if (!ready) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else {
      children.add(
        InsightsChartCard(
          metric: _metric,
          selected: _selected,
          data: buildInsightChartData(
            metric: _metric,
            days: week.days,
            occurrences: occs,
            habitWeek: habitWeek,
            kcalDays: kcalDays,
            spendDays: spendDays,
            kcalGoal: kcalGoal,
            currency: currency,
          ),
          onMetricSelected: (InsightMetric m) {
            setState(() {
              _metric = m;
              _selected = null;
            });
          },
          onBarTap: (int i) => setState(() => _selected = i),
        ),
      );
    }

    final List<Suggestion> open = tipsOn
        ? suggestions.value ?? const <Suggestion>[]
        : const <Suggestion>[];
    if (open.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
          child: Text(
            "What I'd change",
            style: auroraSans(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: c.ink,
            ),
          ),
        ),
      );
      for (final Suggestion s in open) {
        children.add(SuggestionCard(suggestion: s, onAccept: widget.onAccept));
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
      children: children,
    );
  }
}
