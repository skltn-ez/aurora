/// The metric picker, headline sentence and 7-day bar chart card for Insights.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'insights_chart_data.dart';
import 'insights_format.dart';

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

/// Card with the 4-metric segmented control, selected-day sentence, and bars.
class InsightsChartCard extends StatelessWidget {
  const InsightsChartCard({
    super.key,
    required this.metric,
    required this.selected,
    required this.data,
    required this.onMetricSelected,
    required this.onBarTap,
  });

  final InsightMetric metric;
  final int? selected;
  final InsightChartData data;
  final ValueChanged<InsightMetric> onMetricSelected;
  final ValueChanged<int> onBarTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int sel = _selectedIndex();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AuroraSegmentedControl<InsightMetric>(
              options: _metricOptions,
              selected: metric,
              onSelected: onMetricSelected,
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
                    bars: _bars(context, sel),
                    goalValue: data.goalValue,
                    goalLabel: data.goalLabel,
                    onBarTap: onBarTap,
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
  int _selectedIndex() {
    if (selected != null && selected! >= 0 && selected! < data.values.length) {
      return selected!;
    }
    var best = 0;
    for (var i = 1; i < data.values.length; i++) {
      if (data.values[i] > data.values[best]) best = i;
    }
    return best;
  }

  List<AuroraBar> _bars(BuildContext context, int sel) {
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
}
