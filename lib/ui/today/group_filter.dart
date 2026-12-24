/// Group filter chips and the pure rules behind them.
library;

import 'package:aurora/data/data.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'plan_rows.dart';

/// A group that can be picked in a filter row.
class GroupFilterOption {
  const GroupFilterOption({required this.id, required this.label, this.color});

  final String id;
  final String label;

  /// ARGB group colour, or null for non-group options.
  final int? color;

  bool get hasDot => color != null;
}

/// Real group ids that appear in [todayTasks], in [groups] order.
List<String> todayGroupIds(
  List<TaskOccurrence> todayTasks,
  Map<String, TaskGroup> groups,
) {
  final Set<String> present = <String>{
    for (final TaskOccurrence o in todayTasks)
      if (o.task.groupId != null && groups.containsKey(o.task.groupId))
        o.task.groupId!,
  };
  return <String>[
    for (final TaskGroup g in groups.values)
      if (present.contains(g.id)) g.id,
  ];
}

/// The selected Today group, falling back to `all` when it is no longer
/// available.
String resolveTodayGroupSelection({
  required String selected,
  required List<String> availableGroupIds,
}) {
  if (selected != 'all' && !availableGroupIds.contains(selected)) return 'all';
  return selected;
}

/// Today's tasks that match [selectedGroupId] (`all` shows every task).
List<TaskOccurrence> visibleTodayTasks(
  List<TaskOccurrence> todayTasks,
  String selectedGroupId,
) {
  if (selectedGroupId == 'all') return todayTasks;
  return <TaskOccurrence>[
    for (final TaskOccurrence o in todayTasks)
      if (o.task.groupId == selectedGroupId) o,
  ];
}

/// Whether the Today card shows the Groups button.
bool showTodayGroupsButton(List<String> availableGroupIds) =>
    availableGroupIds.length > 1;

/// Real group ids that appear in agenda [rows], in [groups] order.
List<String> agendaGroupIds(List<PlanRow> rows, Map<String, TaskGroup> groups) {
  final Set<String> present = <String>{
    for (final PlanRow r in rows)
      if (r.task?.task.groupId != null &&
          groups.containsKey(r.task!.task.groupId))
        r.task!.task.groupId!,
  };
  return <String>[
    for (final TaskGroup g in groups.values)
      if (present.contains(g.id)) g.id,
  ];
}

/// Whether the agenda has any event row to offer the Events chip.
bool agendaHasEvents(List<PlanRow> rows) =>
    rows.any((PlanRow r) => r.kind == PlanKind.event);

/// The selected agenda filter, falling back to `all` when it is no longer
/// available.
String resolveAgendaGroupSelection({
  required String selected,
  required List<String> availableGroupIds,
  required bool hasEvents,
}) {
  if (selected == 'all') return 'all';
  if (selected == 'events') return hasEvents ? 'events' : 'all';
  if (availableGroupIds.contains(selected)) return selected;
  return 'all';
}

/// Agenda rows that match [selected] (`all` shows every row).
List<PlanRow> visibleAgendaRows(List<PlanRow> rows, String selected) {
  if (selected == 'all') return rows;
  if (selected == 'events') {
    return <PlanRow>[
      for (final PlanRow r in rows)
        if (r.kind == PlanKind.event) r,
    ];
  }
  return <PlanRow>[
    for (final PlanRow r in rows)
      if (r.task?.task.groupId == selected) r,
  ];
}

/// The empty-state text for the agenda filter.
String agendaEmptyText(String selected) => selected == 'all'
    ? 'Nothing coming up. Connect a calendar, or tell me something like "dentist tomorrow at 10".'
    : 'Nothing coming up here. Pick All to see the rest.';

/// Builds the chip options: All, optional Events, then real groups.
List<GroupFilterOption> groupFilterOptions({
  required Map<String, TaskGroup> groups,
  required List<String> groupIds,
  bool includeEvents = false,
}) {
  return <GroupFilterOption>[
    const GroupFilterOption(id: 'all', label: 'All'),
    if (includeEvents) const GroupFilterOption(id: 'events', label: 'Events'),
    for (final String id in groupIds)
      if (groups[id] case final TaskGroup g)
        GroupFilterOption(id: g.id, label: g.name, color: g.color),
  ];
}

/// A sideways row of group filter chips.
class GroupFilterChips extends StatelessWidget {
  const GroupFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.showLabel = 'Show',
    this.unselectedBackground,
  });

  final List<GroupFilterOption> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final String showLabel;
  final Color? unselectedBackground;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    Widget row = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Row(
          children: <Widget>[
            for (int i = 0; i < options.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              _GroupChip(
                option: options[i],
                selected: options[i].id == selected,
                onTap: () => onSelected(options[i].id),
                unselectedBackground: unselectedBackground ?? c.soft,
              ),
            ],
          ],
        ),
      ),
    );
    if (LaptopLayout.of(context)) {
      final ScrollBehavior behavior = ScrollConfiguration.of(context).copyWith(
        dragDevices: const <PointerDeviceKind>{
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
        },
      );
      row = ScrollConfiguration(behavior: behavior, child: row);
    }
    return Semantics(label: showLabel, child: row);
  }
}

class _GroupChip extends StatelessWidget {
  const _GroupChip({
    required this.option,
    required this.selected,
    required this.onTap,
    required this.unselectedBackground,
  });

  final GroupFilterOption option;
  final bool selected;
  final VoidCallback onTap;
  final Color unselectedBackground;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color bg = selected ? c.pill : unselectedBackground;
    final Color ink = selected ? c.onpill : c.ink;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: option.label,
      toggled: selected,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (option.hasDot) ...<Widget>[
                  ExcludeSemantics(
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Color(option.color!),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                ],
                Text(
                  option.label,
                  style: theme.text.body15.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
