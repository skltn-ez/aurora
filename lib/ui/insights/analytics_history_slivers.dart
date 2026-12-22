/// Lazy sliver list for the filterable change history in Analytics.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../money/money_format.dart';
import '../shared/shared.dart';
import 'analytics_summary_cards.dart';

/// The History card as slivers. With entries, the day groups and rows are
/// a [SliverList] so only visible rows are built; the card's rounded
/// chrome is painted by the top box, each item's own background and a
/// rounded bottom cap, which looks exactly like one [AuroraCard].
List<Widget> analyticsHistorySlivers({
  required BuildContext context,
  required AsyncValue<List<ChangeEntry>> history,
  required bool anyHistory,
  required String? selectedKind,
  required ValueChanged<String?> onKindSelected,
  required AppClock clock,
  required ValueChanged<ChangeEntry> onUndo,
}) {
  final AuroraTheme theme = AuroraTheme.of(context);
  final AuroraColors c = theme.colors;
  final List<ChangeEntry>? all = history.value;
  final List<ChangeEntry> shown = all ?? const <ChangeEntry>[];
  final String today = clock.today();

  final Widget filter = AuroraSegmentedOptions<String?>(
    options: <AuroraSegmentedOption<String?>>[
      const AuroraSegmentedOption<String?>(value: null, label: 'All'),
      for (final String kind in analyticsKindOrder)
        AuroraSegmentedOption<String?>(
          value: kind,
          label: analyticsKindMeta(kind, c).name,
        ),
    ],
    selected: selectedKind,
    onSelected: onKindSelected,
  );

  if (!history.hasValue || shown.isEmpty) {
    return <Widget>[
      SliverToBoxAdapter(
        child: AuroraCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('History', style: theme.text.title18.copyWith(color: c.ink)),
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
              : _HistoryRow(
                  entry: item as ChangeEntry,
                  clock: clock,
                  onUndo: () => onUndo(item),
                ),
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
  final List<String> days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return <String, List<ChangeEntry>>{for (final String d in days) d: byDay[d]!};
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.entry,
    required this.clock,
    required this.onUndo,
  });

  final ChangeEntry entry;
  final AppClock clock;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String who = entry.who == 'aurora' ? 'Aurora' : 'You';
    final String time = _timeText(entry.atUtc, clock);
    final bool canUndo = entry.undoOf == null && !entry.undone;
    final String sub = '$who, $time${entry.undone ? ' · undone' : ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: analyticsKindMeta(entry.kind, c).color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.summary,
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
              semanticLabel: 'Undo: ${entry.summary}',
              onPressed: onUndo,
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
}
