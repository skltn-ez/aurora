/// The Insights page: a week of tasks, habits, calories or spending as bars,
/// the plain sentence for the picked day, and Aurora's open suggestions with
/// yes/no answers.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_format.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'insights_format.dart';
import 'insights_providers.dart';

/// The four metrics the picker offers, in design order.
enum InsightMetric { tasks, habits, kcal, money }

const List<AuroraSegmentedOption<InsightMetric>> _metricOptions =
    <AuroraSegmentedOption<InsightMetric>>[
      AuroraSegmentedOption<InsightMetric>(
        value: InsightMetric.tasks,
        label: 'Tasks',
      ),
      AuroraSegmentedOption<InsightMetric>(
        value: InsightMetric.habits,
        label: 'Habits',
      ),
      AuroraSegmentedOption<InsightMetric>(
        value: InsightMetric.kcal,
        label: 'Calories',
      ),
      AuroraSegmentedOption<InsightMetric>(
        value: InsightMetric.money,
        label: 'Money',
      ),
    ];

/// Everything one metric's card needs, computed from real data.
class _ChartData {
  const _ChartData({
    required this.days,
    required this.values,
    required this.hasData,
    required this.emptyText,
    required this.head,
    required this.sub,
    required this.goalValue,
    required this.goalLabel,
    required this.weekSummary,
    required this.valueLabel,
    required this.semanticLabel,
    required this.barColor,
  });

  /// The seven `yyyy-MM-dd` keys, oldest first.
  final List<String> days;

  /// 7 values, oldest first, ending today.
  final List<double> values;
  final bool hasData;
  final String emptyText;

  /// The sentence for the picked day index.
  final String Function(int sel) head;
  final String sub;
  final double? goalValue;
  final String? goalLabel;

  /// Whole-chart text equivalent for screen readers.
  final String weekSummary;

  /// Label shown above the selected bar only.
  final String Function(int index, double value) valueLabel;
  final String Function(int index, double value) semanticLabel;
  final Color Function(AuroraColors c, bool selected) barColor;
}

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
      showMoneyToast(messenger, "Couldn't load insights. Try again.");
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
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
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
        _chartCard(
          context,
          _chartData(
            metric: _metric,
            days: week.days,
            occurrences: occs,
            habitWeek: habitWeek,
            kcalDays: kcalDays,
            spendDays: spendDays,
            kcalGoal: kcalGoal,
            currency: currency,
          ),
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
        children.add(_SuggestionCard(suggestion: s, onAccept: widget.onAccept));
      }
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

  Widget _chartCard(BuildContext context, _ChartData data) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int sel = _selectedIndex(data);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AuroraSegmentedControl<InsightMetric>(
              options: _metricOptions,
              selected: _metric,
              onSelected: (InsightMetric m) {
                setState(() {
                  _metric = m;
                  _selected = null;
                });
              },
            ),
            if (data.hasData) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                data.head(sel),
                style: theme.text.title21.copyWith(color: c.ink),
              ),
              const SizedBox(height: 4),
              Text(data.sub, style: theme.text.body15.copyWith(color: c.mute)),
              const SizedBox(height: 14),
              Semantics(
                container: true,
                label: data.weekSummary,
                child: ExcludeSemantics(
                  child: AuroraBarChart(
                    bars: _bars(context, data, sel),
                    goalValue: data.goalValue,
                    goalLabel: data.goalLabel,
                    onBarTap: (int i) => setState(() => _selected = i),
                  ),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Text(
                  data.emptyText,
                  style: theme.text.body16.copyWith(color: c.mute),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The picked bar, or the biggest day of the week until one is picked.
  /// Ties go to the earliest day, like the design's first `indexOf` max.
  int _selectedIndex(_ChartData data) {
    if (_selected != null &&
        _selected! >= 0 &&
        _selected! < data.values.length) {
      return _selected!;
    }
    var best = 0;
    for (var i = 1; i < data.values.length; i++) {
      if (data.values[i] > data.values[best]) best = i;
    }
    return best;
  }

  List<AuroraBar> _bars(BuildContext context, _ChartData data, int sel) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    return <AuroraBar>[
      for (var i = 0; i < data.values.length; i++)
        AuroraBar(
          day: insightWeekdayShortName(data.days[i]),
          value: data.values[i],
          color: data.barColor(c, i == sel),
          valueLabel: i == sel ? data.valueLabel(i, data.values[i]) : '',
          selected: i == sel,
          semanticLabel: data.semanticLabel(i, data.values[i]),
        ),
    ];
  }

  _ChartData _chartData({
    required InsightMetric metric,
    required List<String> days,
    required List<TaskOccurrence> occurrences,
    required HabitWeek habitWeek,
    required List<DayAmount> kcalDays,
    required List<DayAmount> spendDays,
    required int kcalGoal,
    required String currency,
  }) {
    switch (metric) {
      case InsightMetric.tasks:
        final List<int> perDay = List<int>.filled(7, 0);
        for (final TaskOccurrence o in occurrences) {
          if (!o.done) continue;
          final int i = daysBetween(days.first, o.day);
          if (i >= 0 && i < 7) perDay[i]++;
        }
        final int total = perDay.fold<int>(0, (int a, int b) => a + b);
        final List<double> values = <double>[
          for (final int n in perDay) n.toDouble(),
        ];
        return _ChartData(
          days: days,
          values: values,
          hasData: total > 0,
          emptyText: 'No finished tasks yet this week.',
          head: (int sel) =>
              '${insightWeekdayName(days[sel])}: '
              '${groupedNum(values[sel])} '
              'task${values[sel] == 1 ? '' : 's'} done',
          sub: '$total done across the week',
          goalValue: null,
          goalLabel: null,
          weekSummary:
              'Tasks done each day this week: ${_weekText(days, values)}',
          valueLabel: (int i, double v) => groupedNum(v),
          semanticLabel: (int i, double v) =>
              '${insightWeekdayName(days[i])}, ${groupedNum(v)} '
              'task${v == 1 ? '' : 's'} done',
          barColor: (AuroraColors c, bool sel) => sel ? c.actionBlue : c.rest,
        );
      case InsightMetric.habits:
        final int doneAll = habitWeek.done.fold<int>(
          0,
          (int a, int b) => a + b,
        );
        final int planAll = habitWeek.planned.fold<int>(
          0,
          (int a, int b) => a + b,
        );
        final List<double> values = <double>[
          for (final int n in habitWeek.done) n.toDouble(),
        ];
        return _ChartData(
          days: days,
          values: values,
          hasData: doneAll > 0,
          emptyText: habitWeek.habitCount == 0
              ? 'No habits yet. Add one and this fills in.'
              : planAll == 0
              ? 'No habits planned this week.'
              : 'No habits finished yet this week.',
          head: (int sel) => habitWeek.planned[sel] == 0
              ? '${insightWeekdayName(days[sel])}: nothing planned'
              : '${insightWeekdayName(days[sel])}: '
                    '${groupedNum(values[sel])} '
                    'of ${habitWeek.planned[sel]} '
                    'habit${habitWeek.planned[sel] == 1 ? '' : 's'}',
          sub: '$doneAll of $planAll done across the week',
          goalValue: null,
          goalLabel: null,
          weekSummary:
              'Habits finished each day this week: '
              '${_weekText(days, values)}',
          valueLabel: (int i, double v) => groupedNum(v),
          semanticLabel: (int i, double v) => habitWeek.planned[i] == 0
              ? '${insightWeekdayName(days[i])}, nothing planned'
              : '${insightWeekdayName(days[i])}, ${groupedNum(v)} of '
                    '${habitWeek.planned[i]} '
                    'habit${habitWeek.planned[i] == 1 ? '' : 's'}',
          barColor: (AuroraColors c, bool sel) => sel ? c.green : c.rest,
        );
      case InsightMetric.kcal:
        final List<double> values = <double>[
          for (final DayAmount d in kcalDays) d.amount,
        ];
        final double total = values.fold<double>(
          0,
          (double a, double b) => a + b,
        );
        return _ChartData(
          days: days,
          values: values,
          hasData: total > 0,
          emptyText: 'No food logged yet this week.',
          head: (int sel) {
            if (values[sel] == 0) {
              return '${insightWeekdayName(days[sel])}: nothing logged';
            }
            final double diff = values[sel] - kcalGoal;
            if (diff == 0) {
              return '${insightWeekdayName(days[sel])}: right on your goal';
            }
            return '${insightWeekdayName(days[sel])}: '
                '${groupedNum(diff.abs())} kcal '
                '${diff > 0 ? 'over' : 'under'}';
          },
          sub: 'Dashed line is your ${groupedNum(kcalGoal)} goal',
          goalValue: kcalGoal.toDouble(),
          goalLabel: 'Dashed line is your $kcalGoal kcal goal',
          weekSummary:
              'Calories each day this week: ${_weekText(days, values)}',
          valueLabel: (int i, double v) => groupedNum(v),
          semanticLabel: (int i, double v) =>
              '${insightWeekdayName(days[i])}, ${groupedNum(v)} kcal',
          barColor: (AuroraColors c, bool sel) => sel ? c.orange : c.rest,
        );
      case InsightMetric.money:
        final List<double> values = <double>[
          for (final DayAmount d in spendDays) d.amount,
        ];
        final double total = values.fold<double>(
          0,
          (double a, double b) => a + b,
        );
        return _ChartData(
          days: days,
          values: values,
          hasData: total > 0,
          emptyText: 'No spending this week.',
          head: (int sel) =>
              '${insightWeekdayName(days[sel])}: '
              '${formatMinor(minorOf(values[sel]), currency: currency)} spent',
          sub:
              '${formatMinor(minorOf(total), currency: currency)} '
              'spent across the week',
          goalValue: null,
          goalLabel: null,
          weekSummary:
              'Spending each day this week: ${_weekText(days, values)}',
          valueLabel: (int i, double v) =>
              formatMinor(minorOf(v), currency: currency),
          semanticLabel: (int i, double v) =>
              '${insightWeekdayName(days[i])}, '
              '${formatMinor(minorOf(v), currency: currency)} spent',
          barColor: (AuroraColors c, bool sel) => sel ? c.lime : c.rest,
        );
    }
  }

  String _weekText(List<String> days, List<double> values) {
    return <String>[
      for (var i = 0; i < days.length; i++)
        '${insightWeekdayShortName(days[i])} ${groupedNum(values[i])}',
    ].join(', ');
  }
}

/// One open suggestion with Yes / No answers. No always works: it marks the
/// suggestion dismissed through [SuggestionRepository.decide], which logs
/// the change for Analytics. Yes only appears when the page was given an
/// [onAccept]; that callback owns the real action and its write.
class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({required this.suggestion, this.onAccept});

  final Suggestion suggestion;
  final void Function(Suggestion suggestion)? onAccept;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    String state,
  ) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await ref.read(suggestionRepositoryProvider).decide(suggestion.id, state);
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(messenger, "Couldn't save that. Try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuroraCard(
        radius: theme.radii.r24,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              suggestion.title,
              style: auroraSans(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.3,
                color: c.ink,
              ),
            ),
            if (suggestion.body.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                suggestion.body,
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: <Widget>[
                if (onAccept != null)
                  AuroraPillButton(
                    label: 'Yes',
                    minHeight: 46,
                    semanticLabel: 'Yes to: ${suggestion.title}',
                    onPressed: () => onAccept!(suggestion),
                  ),
                AuroraPillButton(
                  label: 'No',
                  kind: AuroraPillButtonKind.soft,
                  minHeight: 46,
                  semanticLabel: 'No to: ${suggestion.title}',
                  onPressed: () => _decide(context, ref, 'dismissed'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
