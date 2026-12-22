/// Planner inputs for calendar events: one item per real event, however many
/// copies of it are stored.
///
/// The item's id is the lowest row id of its group, so the key the planner
/// builds (`event:<id>:<day>`) is the one a single, unmerged row always had.
/// The lead is the longest one in the group, so a copy with no reminder does
/// not cancel another copy's reminder.
library;

import '../../../data/data.dart';
import 'planner.dart';

/// The reminder items for [rows] whose day falls in [fromDay]..[toDay].
/// Groups with no lead (0 on every copy) produce nothing. The result does
/// not depend on the order of [rows].
List<EventReminderItem> eventReminderItems(
  Iterable<CalendarEvent> rows, {
  required AppClock ctx,
  required String fromDay,
  required String toDay,
}) {
  final inWindow = <CalendarEvent>[
    for (final e in rows)
      if (!e.allDay &&
          e.startMinutes != null &&
          e.day.compareTo(fromDay) >= 0 &&
          e.day.compareTo(toDay) <= 0)
        e,
  ];
  final out = <EventReminderItem>[];
  for (final group in groupEventRows(
    inWindow,
    zones: ctx.zones,
    defaultZone: ctx.zoneName,
  )) {
    final first = group.first;
    final lead = group
        .map((CalendarEvent e) => e.reminderLeadMinutes)
        .reduce((int a, int b) => a > b ? a : b);
    if (lead <= 0) continue;
    out.add(
      EventReminderItem(
        id: first.id,
        title: first.title,
        day: first.day,
        startMinutes: first.startMinutes!,
        timeZone: first.timeZone,
        leadMinutes: lead,
      ),
    );
  }
  return out;
}
