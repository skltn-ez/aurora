/// Chart data models and metric builders for the Insights page.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../money/money_format.dart';
import '../shared/shared.dart';
import 'insights_format.dart';
import 'insights_providers.dart';

/// The four metrics the picker offers, in design order.
enum InsightMetric { tasks, habits, kcal, money }

/// Everything one metric's card needs, computed from real data.
class InsightChartData {
  const InsightChartData({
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

/// Computes [InsightChartData] for [metric] from the week's live data.
InsightChartData buildInsightChartData({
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
      return InsightChartData(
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
            'Tasks done each day this week: '
            '${insightWeekSummary(days, values)}',
        valueLabel: (int i, double v) => groupedNum(v),
        semanticLabel: (int i, double v) =>
            '${insightWeekdayName(days[i])}, ${groupedNum(v)} '
            'task${v == 1 ? '' : 's'} done',
        barColor: (AuroraColors c, bool sel) => sel ? c.actionBlue : c.rest,
      );
    case InsightMetric.habits:
      final int doneAll = habitWeek.done.fold<int>(0, (int a, int b) => a + b);
      final int planAll = habitWeek.planned.fold<int>(
        0,
        (int a, int b) => a + b,
      );
      final List<double> values = <double>[
        for (final int n in habitWeek.done) n.toDouble(),
      ];
      return InsightChartData(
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
            '${insightWeekSummary(days, values)}',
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
      return InsightChartData(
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
            'Calories each day this week: ${insightWeekSummary(days, values)}',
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
      return InsightChartData(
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
            'Spending each day this week: ${insightWeekSummary(days, values)}',
        valueLabel: (int i, double v) =>
            formatMinor(minorOf(v), currency: currency),
        semanticLabel: (int i, double v) =>
            '${insightWeekdayName(days[i])}, '
            '${formatMinor(minorOf(v), currency: currency)} spent',
        barColor: (AuroraColors c, bool sel) => sel ? c.lime : c.rest,
      );
  }
}
