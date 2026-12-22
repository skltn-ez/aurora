/// The Agenda ("What's next") page: every timed task and event grouped by
/// day, with the calendar sync status bar at the bottom.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';
import 'event_sheet.dart';
import 'task_sheet.dart';

/// Full agenda of timed items for the next two weeks.
class AgendaPage extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AppClock clock = ref.watch(appClockProvider);
    ref.watch(todayKeyProvider);
    // Re-builds each minute, so events leave the list as they end.
    ref.watch(nowTickProvider);
    final String today = clock.today();
    final Map<String, String> names =
        ref.watch(calendarNamesProvider).value ?? const <String, String>{};
    final bool writesOn = ref.watch(calendarWritesEnabledProvider);
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};

    final List<TaskOccurrence> tasks =
        ref.watch(taskOccurrencesProvider).value ?? const <TaskOccurrence>[];
    final List<TaskOccurrence> open =
        ref.watch(openTasksProvider).value ?? const <TaskOccurrence>[];
    final List<AgendaItem> events =
        ref.watch(calendarItemsProvider).value ?? const <AgendaItem>[];
    final Set<String> sources =
        ref.watch(eventSourcesProvider).value ?? const <String>{};

    // The agenda lists timed items only, like the design's plans list.
    // Overdue one-offs join under their own (past) day heading.
    // Done tasks and events that have ended are left out (upcomingItems).
    final List<AgendaItem> items = upcomingItems(
      mergeAgendaItems(<TaskOccurrence>[
        ...tasks,
        for (final TaskOccurrence o in open)
          if (o.day.compareTo(today) < 0) o,
      ], events),
      clock: clock,
      zone: defaultZone(settings, clock),
    );
    final Map<String, List<AgendaItem>> byDay = <String, List<AgendaItem>>{};
    for (final AgendaItem item in items) {
      byDay.putIfAbsent(item.day, () => <AgendaItem>[]).add(item);
    }
    final List<String> days = byDay.keys.toList()..sort();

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
                  if (days.isEmpty)
                    AuroraCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Nothing with a time yet. Connect a calendar, or tell me something like "dentist tomorrow at 10".',
                        style: theme.text.body16.copyWith(color: c.mute),
                      ),
                    )
                  else
                    for (final String day in days)
                      _dayCard(
                        context,
                        dayHeading(day, today: today),
                        byDay[day]!,
                        settings,
                        names,
                        writesOn,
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

  Widget _header(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: <Widget>[
          AuroraIconButton(
            icon: Icon(Icons.arrow_back, size: 22, color: c.ink),
            semanticLabel: 'Back to Today',
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "What's next",
              style: theme.text.script34.copyWith(color: c.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayCard(
    BuildContext context,
    String heading,
    List<AgendaItem> rows,
    Map<String, Setting> settings,
    Map<String, String> names,
    bool writesOn,
  ) {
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
            for (final AgendaItem item in rows)
              AuroraPressable(
                onTap: () => _open(context, item),
                semanticLabel: item.title,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 74,
                        child: Text(
                          clockText(item.startMinutes ?? 0),
                          style: theme.text.button15.copyWith(color: c.ink),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text(
                              item.title,
                              style: theme.text.body15Semi.copyWith(
                                color: c.ink,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                agendaFrom(
                                  item,
                                  settings: settings,
                                  names: names,
                                  writesOn: writesOn,
                                ),
                                style: theme.text.body15.copyWith(
                                  color: c.mute2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, AgendaItem item) {
    if (item.isEvent) {
      if (item.eventId != null) showEventSheet(context, item.eventId!);
    } else if (item.taskId != null) {
      showTaskSheet(context, taskId: item.taskId, day: item.day);
    }
  }

  Widget _bottomBar(BuildContext context, Set<String> sources) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool connected = sources.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
          if (!connected && onOpenCalendars != null)
            AuroraPillButton(
              label: 'Connect',
              minHeight: 56,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              onPressed: onOpenCalendars,
            )
          else if (connected && onSyncNow != null)
            AuroraPillButton(
              label: 'Sync now',
              minHeight: 56,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              onPressed: onSyncNow,
            ),
        ],
      ),
    );
  }
}
