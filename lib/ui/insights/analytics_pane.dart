/// The Analytics pane (the Settings "log" pane in the design): 7-day change
/// totals, per-kind bars, the filterable change history with per-row Undo,
/// and the tracking switch with clear-history.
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
({String name, Color color}) _kindMeta(String kind, AuroraColors c) {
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

/// The Analytics pane. [onBack] returns to the Settings root.
class AnalyticsPane extends ConsumerStatefulWidget {
  const AnalyticsPane({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<AnalyticsPane> createState() => _AnalyticsPaneState();
}

class _AnalyticsPaneState extends ConsumerState<AnalyticsPane> {
  /// The history kind filter; null shows everything ("All").
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AsyncValue<AnalyticsSummary> summary = ref.watch(
      analyticsSummaryProvider,
    );
    final AsyncValue<List<ChangeEntry>> history = ref.watch(
      analyticsHistoryProvider(_kind),
    );
    final bool tracking = ref.watch(analyticsTrackingProvider);
    final AppClock ctx = ref.watch(appClockProvider);

    ref.listen<AsyncValue<AnalyticsSummary>>(analyticsSummaryProvider, (
      _,
      AsyncValue<AnalyticsSummary> next,
    ) {
      if (!next.hasError) return;
      final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
        context,
      );
      if (messenger != null) {
        showMoneyToast(messenger, "Couldn't load analytics. Try again.");
      }
    });

    return Column(
      children: <Widget>[
        _header(context),
        Expanded(
          // Slivers, not a ListView of cards: the history rows are built
          // lazily, so a log with thousands of entries scrolls smoothly.
          child: CustomScrollView(
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                sliver: SliverMainAxisGroup(
                  slivers: <Widget>[
                    if (summary.hasError)
                      SliverToBoxAdapter(
                        child: AuroraEmptyState(
                          title: "Couldn't load analytics",
                          message:
                              'Nothing was changed. Try again in a moment.',
                          action: AuroraPillButton(
                            label: 'Try again',
                            kind: AuroraPillButtonKind.soft,
                            onPressed: () =>
                                ref.invalidate(analyticsSummaryProvider),
                          ),
                        ),
                      )
                    else if (!summary.hasValue)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else ...<Widget>[
                      SliverToBoxAdapter(
                        child: _summaryCard(context, summary.requireValue),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      SliverToBoxAdapter(
                        child: _kindsCard(context, summary.requireValue),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      ..._historySlivers(context, history, ctx),
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      SliverToBoxAdapter(
                        child: _settingsCard(context, tracking),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            tracking
                                ? 'What you type into key boxes is never '
                                      'written down.'
                                : 'Tracking is off, so new changes are not '
                                      'written down.',
                            style: theme.text.body15.copyWith(color: c.mute),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: <Widget>[
          AuroraIconButton(
            icon: Icon(Icons.arrow_back, size: 22, color: c.ink),
            semanticLabel: 'Back',
            onPressed: widget.onBack,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Analytics',
                style: theme.text.script34.copyWith(color: c.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, AnalyticsSummary s) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String today = ref.read(appClockProvider).today();
    final List<String> dayKeys = <String>[
      for (var i = 6; i >= 0; i--) addDays(today, -i),
    ];
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${s.total} ${s.total == 1 ? 'change' : 'changes'} in 7 days',
            style: theme.text.title21.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            s.total == 0
                ? 'New changes will show up here'
                : '${s.byAurora} made by Aurora, '
                      '${s.total - s.byAurora} by you',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 14),
          Semantics(
            container: true,
            label:
                'Changes a day: '
                '${_weekText(dayKeys, s.daily)}',
            child: ExcludeSemantics(
              child: AuroraBarChart(
                barMaxHeight: 78,
                bars: <AuroraBar>[
                  for (var i = 0; i < 7; i++)
                    AuroraBar(
                      day: insightWeekdayShortName(dayKeys[i]),
                      value: s.daily[i].toDouble(),
                      color: i == 6 ? c.ink : c.rest,
                      valueLabel: '${s.daily[i]}',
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

  Widget _kindsCard(BuildContext context, AnalyticsSummary s) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int kindMax = analyticsKindOrder.fold<int>(
      1,
      (int a, String k) => (s.byKind[k] ?? 0) > a ? s.byKind[k]! : a,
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
              child: _kindRow(context, kind, s.byKind[kind] ?? 0, kindMax),
            ),
        ],
      ),
    );
  }

  Widget _kindRow(BuildContext context, String kind, int count, int kindMax) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final ({String name, Color color}) meta = _kindMeta(kind, c);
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

  /// The History card as slivers. With entries, the day groups and rows are
  /// a [SliverList] so only visible rows are built; the card's rounded
  /// chrome is painted by the top box, each item's own background and a
  /// rounded bottom cap, which looks exactly like one [AuroraCard].
  List<Widget> _historySlivers(
    BuildContext context,
    AsyncValue<List<ChangeEntry>> history,
    AppClock ctx,
  ) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<ChangeEntry>? all = history.value;
    final List<ChangeEntry> shown = all ?? const <ChangeEntry>[];
    final bool anyHistory =
        (ref.watch(analyticsHistoryProvider(null)).value ??
                const <ChangeEntry>[])
            .isNotEmpty;
    final String today = ctx.today();

    final Widget filter = AuroraSegmentedOptions<String?>(
      options: <AuroraSegmentedOption<String?>>[
        const AuroraSegmentedOption<String?>(value: null, label: 'All'),
        for (final String kind in analyticsKindOrder)
          AuroraSegmentedOption<String?>(
            value: kind,
            label: _kindMeta(kind, c).name,
          ),
      ],
      selected: _kind,
      onSelected: (String? k) => setState(() => _kind = k),
    );

    if (!history.hasValue || shown.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: AuroraCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'History',
                  style: theme.text.title18.copyWith(color: c.ink),
                ),
                const SizedBox(height: 8),
                filter,
                if (!history.hasValue)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
                    child: Text(
                      anyHistory
                          ? 'No changes here yet.'
                          : 'Nothing written down yet.',
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ];
    }

    // Flatten day headers and rows into one lazy item list: a String marks
    // a day header, a ChangeEntry a row.
    final List<Object> items = <Object>[];
    for (final MapEntry<String, List<ChangeEntry>> group in _groups(
      shown,
    ).entries) {
      items.add(group.key);
      items.addAll(group.value);
    }
    final double radius = theme.radii.r28;

    return <Widget>[
      SliverToBoxAdapter(
        child: Container(
          decoration: BoxDecoration(
            color: theme.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('History', style: theme.text.title18.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              filter,
            ],
          ),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate((BuildContext context, int index) {
          final Object item = items[index];
          final bool last = index == items.length - 1;
          return Container(
            decoration: BoxDecoration(
              color: theme.card,
              borderRadius: last
                  ? BorderRadius.vertical(bottom: Radius.circular(radius))
                  : null,
            ),
            padding: item is String
                ? const EdgeInsets.fromLTRB(20, 16, 20, 2)
                : EdgeInsets.fromLTRB(20, 0, 20, last ? 10 : 0),
            child: item is String
                ? Text(
                    formatRelativeDay(item, today),
                    style: auroraSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      color: c.mute,
                    ),
                  )
                : _row(context, item as ChangeEntry, ctx, c),
          );
        }, childCount: items.length),
      ),
    ];
  }

  /// Groups entries by day, newest day first, entries newest first inside.
  Map<String, List<ChangeEntry>> _groups(List<ChangeEntry> entries) {
    final Map<String, List<ChangeEntry>> byDay = <String, List<ChangeEntry>>{};
    for (final ChangeEntry e in entries) {
      byDay.putIfAbsent(e.day, () => <ChangeEntry>[]).add(e);
    }
    final List<String> days = byDay.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    return <String, List<ChangeEntry>>{
      for (final String d in days) d: byDay[d]!,
    };
  }

  Widget _row(
    BuildContext context,
    ChangeEntry e,
    AppClock ctx,
    AuroraColors c,
  ) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final String who = e.who == 'aurora' ? 'Aurora' : 'You';
    final String time = _timeText(e.atUtc, ctx);
    final bool canUndo = e.undoOf == null && !e.undone;
    final String sub = '$who, $time${e.undone ? ' · undone' : ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: _kindMeta(e.kind, c).color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.summary,
                  style: auroraSans(fontSize: 16, height: 1.3, color: c.ink),
                ),
                Text(sub, style: theme.text.body15.copyWith(color: c.mute2)),
              ],
            ),
          ),
          if (canUndo)
            AuroraPillButton(
              label: 'Undo',
              kind: AuroraPillButtonKind.soft,
              minHeight: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              textStyle: theme.text.button15,
              semanticLabel: 'Undo: ${e.summary}',
              onPressed: () => _undo(e),
            ),
        ],
      ),
    );
  }

  String _timeText(String atUtc, AppClock ctx) {
    try {
      final DateTime utc = DateTime.parse(atUtc).toUtc();
      return clockText(minuteOfDayInZone(utc, ctx.zoneName, ctx.zones));
    } on FormatException {
      return '';
    }
  }

  void _undo(ChangeEntry e) {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger == null) return;
    undoChange(ref.read(historyRepositoryProvider), e.id)
        .then((String? refusal) {
          showMoneyToast(messenger, refusal ?? 'Undone');
        })
        .catchError((Object _) {
          showMoneyToast(messenger, "Couldn't undo that. Try again.");
        });
  }

  Widget _settingsCard(BuildContext context, bool tracking) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AsyncValue<List<ChangeEntry>> all = ref.watch(
      analyticsHistoryProvider(null),
    );
    final bool hasHistory = (all.value ?? const <ChangeEntry>[]).isNotEmpty;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Track changes',
                        style: auroraSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tasks, habits, food, money, memory and settings',
                        style: theme.text.body15.copyWith(color: c.mute2),
                      ),
                    ],
                  ),
                ),
                AuroraSwitch(
                  value: tracking,
                  semanticLabel: 'Track changes',
                  onChanged: (bool v) => _setTracking(v),
                ),
              ],
            ),
          ),
          if (hasHistory)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Clear history',
                          style: auroraSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Your tasks and data stay',
                          style: theme.text.body15.copyWith(color: c.mute2),
                        ),
                      ],
                    ),
                  ),
                  AuroraPillButton(
                    label: 'Clear',
                    kind: AuroraPillButtonKind.danger,
                    minHeight: 44,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    textStyle: theme.text.button15,
                    semanticLabel: 'Clear history',
                    onPressed: _confirmClear,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _setTracking(bool value) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await ref
          .read(settingsRepositoryProvider)
          .setBool(SettingKeys.trackChanges, value);
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(messenger, "Couldn't save that. Try again.");
      }
    }
  }

  void _confirmClear() {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    showAuroraBottomSheet<void>(
      context: context,
      semanticLabel: 'Clear history',
      builder: (BuildContext sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Clear history?',
              style: theme.text.title18.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              'Your tasks and data stay. This only removes the change '
              'history, and it cannot be undone.',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: AuroraPillButton(
                    label: 'Keep it',
                    kind: AuroraPillButtonKind.soft,
                    onPressed: () => Navigator.of(sheetContext).maybePop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AuroraPillButton(
                    label: 'Clear history',
                    kind: AuroraPillButtonKind.danger,
                    onPressed: () {
                      Navigator.of(sheetContext).maybePop();
                      _clearHistory();
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearHistory() async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await ref.read(historyRepositoryProvider).clearHistory();
      if (messenger != null) showMoneyToast(messenger, 'History cleared');
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(messenger, "Couldn't clear history. Try again.");
      }
    }
  }

  String _weekText(List<String> days, List<int> values) {
    return <String>[
      for (var i = 0; i < days.length; i++)
        '${insightWeekdayShortName(days[i])} ${values[i]}',
    ].join(', ');
  }
}
