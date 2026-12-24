/// The Agenda ("What's next") page: every timed task and event grouped by
/// day, with the calendar sync status bar at the bottom.
library;

import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../habits/habit_actions.dart';
import '../habits/habit_providers.dart';
import '../habits/habit_sheet.dart';
import '../habits/habit_view.dart';
import '../shared/shared.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';
import 'event_sheet.dart';
import 'group_filter.dart';
import 'kind_mark.dart';
import 'plan_rows.dart';
import 'task_rows.dart';
import 'task_sheet.dart';
import 'today_actions.dart';

/// Full agenda of timed items for the next two weeks.
class AgendaPage extends ConsumerStatefulWidget {
  const AgendaPage({
    super.key,
    this.onBack,
    this.onOpenCalendars,
    this.onSyncNow,
  });

  final VoidCallback? onBack;
  final VoidCallback? onOpenCalendars;
  final VoidCallback? onSyncNow;

  @override
  ConsumerState<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends ConsumerState<AgendaPage> {
  bool _earlierOpen = false;
  String _selected = 'all';

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AppClock clock = ref.watch(appClockProvider);
    ref.watch(todayKeyProvider);
    // Re-builds each minute, so rows turn late or fold away on time.
    ref.watch(nowTickProvider);
    final String today = clock.today();
    final Map<String, String> names =
        ref.watch(calendarNamesProvider).value ?? const <String, String>{};
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};

    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final Map<String, TaskGroup> groupById = <String, TaskGroup>{
      for (final TaskGroup g in groups) g.id: g,
    };
    final List<TaskOccurrence> tasks =
        ref.watch(taskOccurrencesProvider).value ?? const <TaskOccurrence>[];
    final List<TaskOccurrence> open =
        ref.watch(openTasksProvider).value ?? const <TaskOccurrence>[];
    final List<AgendaItem> events =
        ref.watch(calendarItemsProvider).value ?? const <AgendaItem>[];
    final List<PlanRow> rows = planRows(
      tasks: <TaskOccurrence>[
        ...tasks,
        for (final TaskOccurrence o in open)
          if (o.day.compareTo(today) < 0) o,
      ],
      events: events,
      habits: ref.watch(habitViewsProvider).value ?? const <HabitVm>[],
      bills: ref.watch(allBillsProvider).value ?? const <Bill>[],
      clock: clock,
      zone: defaultZone(settings, clock),
      calendarNames: names,
      currency: ref.watch(currencyProvider),
      groups: groupById,
    );
    final Set<String> sources =
        ref.watch(eventSourcesProvider).value ?? const <String>{};

    final List<String> groupIds = agendaGroupIds(rows, groupById);
    final bool hasEvents = agendaHasEvents(rows);
    final String selected = resolveAgendaGroupSelection(
      selected: _selected,
      availableGroupIds: groupIds,
      hasEvents: hasEvents,
    );
    final List<PlanRow> visibleRows = visibleAgendaRows(rows, selected);
    final bool showFilters = hasEvents || groupIds.isNotEmpty;

    bool folded(PlanRow r) => r.over && r.day == today;
    final List<PlanRow> earlier = visibleRows.where(folded).toList();
    final List<PlanRow> active = <PlanRow>[
      for (final PlanRow r in visibleRows)
        if (!folded(r)) r,
    ];

    final Map<String, List<PlanRow>> byDay = <String, List<PlanRow>>{};
    for (final PlanRow item in active) {
      byDay.putIfAbsent(item.day, () => <PlanRow>[]).add(item);
    }
    final List<String> days = byDay.keys.toList()..sort();

    if (LaptopLayout.of(context)) {
      return Scaffold(
        backgroundColor: c.ground,
        body: Column(
          children: <Widget>[
            _header(context, laptop: true),
            Expanded(
              child: AuroraLaptopScroll(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                sections: <AuroraColumnSection>[
                  if (showFilters)
                    AuroraColumnSection(
                      GroupFilterChips(
                        options: groupFilterOptions(
                          groups: groupById,
                          groupIds: groupIds,
                          includeEvents: hasEvents,
                        ),
                        selected: selected,
                        onSelected: (String id) =>
                            setState(() => _selected = id),
                        unselectedBackground: c.card,
                      ),
                      wide: true,
                    ),
                  if (earlier.isNotEmpty)
                    AuroraColumnSection(_earlierCard(context, earlier)),
                  if (days.isEmpty)
                    AuroraColumnSection(
                      AuroraCard(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          agendaEmptyText(selected),
                          style: theme.text.body16.copyWith(color: c.mute),
                        ),
                      ),
                    )
                  else
                    for (final String day in days)
                      AuroraColumnSection(
                        _dayCard(
                          context,
                          dayHeading(day, today: today),
                          byDay[day]!,
                        ),
                      ),
                ],
              ),
            ),
            _bottomBar(context, sources, laptop: true),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _header(context),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: <Widget>[
                  if (showFilters)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GroupFilterChips(
                        options: groupFilterOptions(
                          groups: groupById,
                          groupIds: groupIds,
                          includeEvents: hasEvents,
                        ),
                        selected: selected,
                        onSelected: (String id) =>
                            setState(() => _selected = id),
                        unselectedBackground: c.card,
                      ),
                    ),
                  if (earlier.isNotEmpty) _earlierCard(context, earlier),
                  if (days.isEmpty)
                    AuroraCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        agendaEmptyText(selected),
                        style: theme.text.body16.copyWith(color: c.mute),
                      ),
                    )
                  else
                    for (final String day in days)
                      _dayCard(
                        context,
                        dayHeading(day, today: today),
                        byDay[day]!,
                      ),
                ],
              ),
            ),
            _bottomBar(context, sources),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, {bool laptop = false}) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Widget title = Expanded(
      child: Text(
        "What's next",
        style: theme.text.script34.copyWith(color: c.ink),
      ),
    );
    if (laptop) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(26, 24, 20, 0),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(children: <Widget>[title]),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: <Widget>[
          AuroraIconButton(
            icon: Icon(Icons.arrow_back, size: 22, color: c.ink),
            semanticLabel: 'Back to Today',
            onPressed: widget.onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
          title,
        ],
      ),
    );
  }

  Widget _earlierCard(BuildContext context, List<PlanRow> rows) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
        child: Column(
          children: <Widget>[
            Semantics(
              expanded: _earlierOpen,
              child: AuroraPressable(
                onTap: () => setState(() => _earlierOpen = !_earlierOpen),
                semanticLabel: 'Earlier today, ${rows.length}',
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Earlier today, ${rows.length}',
                          style: theme.text.body16.copyWith(
                            color: c.mute,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          _earlierOpen ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: c.mute,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_earlierOpen)
              for (int i = 0; i < rows.length; i++)
                _row(context, rows[i], showLine: true),
          ],
        ),
      ),
    );
  }

  Widget _dayCard(BuildContext context, String heading, List<PlanRow> rows) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                heading,
                style: theme.text.title18.copyWith(color: c.ink),
              ),
            ),
            for (int i = 0; i < rows.length; i++)
              _row(context, rows[i], showLine: i > 0),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, PlanRow row, {required bool showLine}) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color titleColor = row.over ? c.mute2 : c.ink;
    // An event that ended is only pale, it was not ticked off.
    final TextDecoration deco = row.over && row.kind != PlanKind.event
        ? TextDecoration.lineThrough
        : TextDecoration.none;

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: showLine ? c.track : Colors.transparent,
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 66 * MediaQuery.textScalerOf(context).scale(1),
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                row.when,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: theme.text.body15.copyWith(
                  color: titleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _mark(context, row),
          Expanded(
            child: AuroraPressable(
              onTap: () => _open(context, row),
              semanticLabel: row.title,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 9, 8, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row.title,
                        style: theme.text.body16.copyWith(
                          color: titleColor,
                          decoration: deco,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (row.sub.isNotEmpty || row.late || row.repeats)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: TaskSubLine(
                            sub: row.sub,
                            late: row.late,
                            groupColor: row.groupColor,
                            repeats: row.repeats,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mark(BuildContext context, PlanRow row) {
    final String undoOr = row.over ? 'Mark as not done' : '';
    return switch (row.kind) {
      PlanKind.task => TaskKindMark(
        done: row.over,
        semanticLabel: '${row.over ? undoOr : 'Mark as done'}: ${row.title}',
        onTap: () => toggleTaskOccurrence(context, ref, row.task!),
      ),
      PlanKind.bill => BillKindMark(
        done: row.over,
        semanticLabel: '${row.over ? undoOr : 'Mark as paid'}: ${row.title}',
        onTap: () => toggleTaskOccurrence(context, ref, row.task!),
      ),
      PlanKind.habit => HabitKindMark(
        share: row.habit!.share,
        semanticLabel: habitTapLabel(row.habit!),
        onTap: () => _tapHabit(row.habit!),
      ),
      PlanKind.event => EventKindMark(
        color: _eventColor(context, row.event!),
        faded: row.over,
      ),
    };
  }

  /// The colour of the first of the event's calendars that has one.
  Color _eventColor(BuildContext context, AgendaItem event) {
    final Map<String, int> colors =
        ref.watch(calendarColorsProvider).value ?? const <String, int>{};
    final int? argb = event.sourceCalendarIds
        .map((String id) => colors[id])
        .nonNulls
        .firstOrNull;
    return argb == null
        ? AuroraTheme.of(context).colors.actionBlue
        : Color(argb).withValues(alpha: 1);
  }

  void _tapHabit(HabitVm habit) {
    if (habit.opensSheet) {
      showHabitSheet(context, habit.id);
    } else {
      unawaited(ref.read(habitActionsProvider).tapRow(habit));
    }
  }

  void _open(BuildContext context, PlanRow row) {
    final String? eventId = row.event?.eventId;
    if (row.habit case final HabitVm habit) {
      showHabitSheet(context, habit.id);
    } else if (row.task case final TaskOccurrence o) {
      showTaskSheet(context, taskId: o.task.id, day: o.day);
    } else if (eventId != null) {
      showEventSheet(context, eventId);
    }
  }

  Widget _bottomBar(
    BuildContext context,
    Set<String> sources, {
    bool laptop = false,
  }) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool connected = sources.isNotEmpty;
    return Container(
      padding: laptop
          // Clear of the Talk button in the corner.
          ? const EdgeInsets.fromLTRB(20, 8, 92, 24)
          : const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                connected ? 'Events up to date' : 'No calendar connected',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          ),
          if (!connected && widget.onOpenCalendars != null)
            AuroraPillButton(
              label: 'Connect',
              minHeight: 56,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              onPressed: widget.onOpenCalendars,
            )
          else if (connected && widget.onSyncNow != null)
            AuroraPillButton(
              label: 'Sync now',
              minHeight: 56,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              onPressed: widget.onSyncNow,
            ),
        ],
      ),
    );
  }
}
