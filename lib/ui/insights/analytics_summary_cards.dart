/// 7-day summary and per-kind breakdown cards for the Analytics pane.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'insights_format.dart';

/// Change kinds in the order the design lists them. `calendar` is Aurora's
/// extra kind (the design counts events under tasks).
const List<String> analyticsKindOrder = <String>[
  'task',
  'habit',
  'food',
  'money',
  'calendar',
  'memory',
  'settings',
];

/// Display name and dot/bar colour for a change kind. Memory's purple is a
/// fixed accent from the design, not an AuroraColors token.
({String name, Color color}) analyticsKindMeta(String kind, AuroraColors c) {
  return switch (kind) {
    'task' => (name: 'Tasks', color: c.actionBlue),
    'habit' => (name: 'Habits', color: c.green),
    'food' => (name: 'Food', color: c.orange),
    'money' => (name: 'Money', color: c.lime),
    'calendar' => (name: 'Calendar', color: c.link),
    'memory' => (name: 'Memory', color: const Color(0xFFA23BC4)),
    _ => (name: 'Settings', color: c.mute3),
  };
}

/// 7-day total changes, Aurora share, and daily bar chart.
class AnalyticsSummaryCard extends StatelessWidget {
  const AnalyticsSummaryCard({
    super.key,
    required this.summary,
    required this.today,
  });

  final AnalyticsSummary summary;
  final String today;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<String> dayKeys = <String>[
      for (var i = 6; i >= 0; i--) addDays(today, -i),
    ];
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${summary.total} '
            '${summary.total == 1 ? 'change' : 'changes'} in 7 days',
            style: theme.text.title21.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            summary.total == 0
                ? 'New changes will show up here'
                : '${summary.byAurora} made by Aurora, '
                      '${summary.total - summary.byAurora} by you',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 14),
          Semantics(
            container: true,
            label:
                'Changes a day: '
                '${insightWeekSummary(dayKeys, summary.daily, group: false)}',
            child: ExcludeSemantics(
              child: AuroraBarChart(
                barMaxHeight: 78,
                bars: <AuroraBar>[
                  for (var i = 0; i < 7; i++)
                    AuroraBar(
                      day: insightWeekdayShortName(dayKeys[i]),
                      value: summary.daily[i].toDouble(),
                      color: i == 6 ? c.ink : c.rest,
                      valueLabel: '${summary.daily[i]}',
                      selected: i == 6,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Per-kind change counts with proportional progress bars.
class AnalyticsKindsCard extends StatelessWidget {
  const AnalyticsKindsCard({super.key, required this.summary});

  final AnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int kindMax = analyticsKindOrder.fold<int>(
      1,
      (int a, String k) =>
          (summary.byKind[k] ?? 0) > a ? summary.byKind[k]! : a,
    );
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'What changed',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          const SizedBox(height: 6),
          for (final String kind in analyticsKindOrder)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _kindRow(
                context,
                kind,
                summary.byKind[kind] ?? 0,
                kindMax,
              ),
            ),
        ],
      ),
    );
  }

  Widget _kindRow(BuildContext context, String kind, int count, int kindMax) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final ({String name, Color color}) meta = analyticsKindMeta(kind, c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                meta.name,
                style: auroraSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: c.ink,
                ),
              ),
            ),
            Text('$count', style: theme.text.body15.copyWith(color: c.mute)),
          ],
        ),
        const SizedBox(height: 5),
        AuroraProgressBar(
          value: count / kindMax,
          height: 8,
          color: meta.color,
          semanticLabel: '${meta.name}, $count',
        ),
      ],
    );
  }
}
