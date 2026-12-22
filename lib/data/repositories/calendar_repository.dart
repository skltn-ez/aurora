/// Calendar events synced from connected accounts.
///
/// Rows are stored one per calendar copy. Listings merge rows that are the
/// same event (see event_identity.dart) into one [AgendaItem]; the rows stay
/// in the database.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../event_identity.dart';
import '../ids.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// The identity fields of one stored row.
EventSpan eventSpanOfRow(CalendarEvent e) => EventSpan(
  title: e.title,
  day: e.day,
  startMinutes: e.startMinutes,
  endMinutes: e.endMinutes,
  allDay: e.allDay,
  timeZone: e.timeZone,
);

/// The identity fields of a merged agenda item.
EventSpan eventSpanOfItem(AgendaItem e) => EventSpan(
  title: e.title,
  day: e.day,
  startMinutes: e.startMinutes,
  endMinutes: e.endMinutes,
  allDay: e.allDay,
  timeZone: e.timeZone,
);

/// Groups stored rows into one list per event, in a stable order. Rows are
/// resolved with [zones] and [defaultZone].
List<List<CalendarEvent>> groupEventRows(
  Iterable<CalendarEvent> rows, {
  required ZoneResolver zones,
  required String defaultZone,
}) => groupSameEvents<CalendarEvent>(
  rows,
  spanOf: eventSpanOfRow,
  idOf: (CalendarEvent e) => e.id,
  zones: zones,
  defaultZone: defaultZone,
);

/// One merged row for a group of rows that are the same event. The first
/// row (lowest id) gives the title and time; the longest reminder lead wins.
AgendaItem agendaItemOfGroup(List<CalendarEvent> group) {
  final CalendarEvent first = group.first;
  final List<String> sources = <String>{
    for (final e in group) e.source,
  }.toList()..sort();
  return AgendaItem(
    key: 'event:${first.id}',
    title: first.title,
    day: first.day,
    isEvent: true,
    startMinutes: first.startMinutes,
    endMinutes: first.endMinutes,
    allDay: first.allDay,
    timeZone: first.timeZone,
    sourceAccount: first.source,
    eventId: first.id,
    eventIds: <String>[for (final e in group) e.id],
    sourceCalendarIds: sources,
    reminderLeadMinutes: group
        .map((CalendarEvent e) => e.reminderLeadMinutes)
        .reduce((int a, int b) => a > b ? a : b),
  );
}

class CalendarRepository {
  CalendarRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  /// Events overlapping [fromDay]..[toDay], one row per stored copy.
  Stream<List<CalendarEvent>> watchRange(String fromDay, String toDay) =>
      watchTables(db, [db.calendarEvents], () async {
        final all = await db.select(db.calendarEvents).get();
        return all
            .where(
              (e) =>
                  e.day.compareTo(fromDay) >= 0 && e.day.compareTo(toDay) <= 0,
            )
            .toList()
          ..sort((a, b) {
            final c = a.day.compareTo(b.day);
            if (c != 0) return c;
            return (a.startMinutes ?? 99999).compareTo(b.startMinutes ?? 99999);
          });
      });

  /// Events from today through [days] days, each real event once: copies of
  /// the same event (other calendars, or twice in one) merge into one item.
  Stream<List<AgendaItem>> watchComingUp({int days = 14}) =>
      watchTables(db, [db.calendarEvents], () async {
        final today = ctx.today();
        final to = addDays(today, days);
        final all = await db.select(db.calendarEvents).get();
        return mergedItemsOf(
          all.where(
            (e) => e.day.compareTo(today) >= 0 && e.day.compareTo(to) <= 0,
          ),
        );
      });

  /// The merged agenda items for [rows], sorted by day then start.
  List<AgendaItem> mergedItemsOf(Iterable<CalendarEvent> rows) {
    final items = <AgendaItem>[
      for (final group in groupEventRows(
        rows,
        zones: ctx.zones,
        defaultZone: ctx.zoneName,
      ))
        agendaItemOfGroup(group),
    ];
    items.sort((a, b) {
      final c = a.day.compareTo(b.day);
      if (c != 0) return c;
      return (a.startMinutes ?? 99999).compareTo(b.startMinutes ?? 99999);
    });
    return items;
  }

  Future<CalendarEvent?> byId(String id) => (db.select(
    db.calendarEvents,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

  /// Every stored row that is the same event as row [id] (including [id]).
  /// Empty when the row does not exist.
  Future<List<CalendarEvent>> sameEventRows(String id) async {
    final row = await byId(id);
    if (row == null) return const <CalendarEvent>[];
    final all = await db.select(db.calendarEvents).get();
    final key = sameEventKey(
      eventSpanOfRow(row),
      zones: ctx.zones,
      defaultZone: ctx.zoneName,
    );
    return [
      for (final e in all)
        if (sameEventKey(
              eventSpanOfRow(e),
              zones: ctx.zones,
              defaultZone: ctx.zoneName,
            ) ==
            key)
          e,
    ]..sort((a, b) => a.id.compareTo(b.id));
  }

  /// Sets the reminder lead of every row that is the same event as [id], in
  /// one transaction and one change-log entry, so one Undo restores them all.
  Future<void> setReminderLeadForGroup(
    String id,
    int leadMinutes, {
    String who = 'user',
  }) => db.transaction(() async {
    final rows = await sameEventRows(id);
    if (rows.isEmpty) return;
    if (rows.every((CalendarEvent r) => r.reminderLeadMinutes == leadMinutes)) {
      return;
    }
    final before = <String, Object?>{};
    final after = <String, Object?>{};
    for (final row in rows) {
      final target = 'event:${row.id}';
      before[target] = await _snap.event(row.id);
      await (db.update(
        db.calendarEvents,
      )..where((e) => e.id.equals(row.id))).write(
        CalendarEventsCompanion(
          reminderLeadMinutes: Value(leadMinutes),
          updatedAtUtc: Value(ctx.clock().toUtc().toIso8601String()),
        ),
      );
      after[target] = await _snap.event(row.id);
    }
    await _recorder.record(
      who: who,
      kind: 'calendar',
      summary: 'Edited ${rows.first.title}',
      before: before,
      after: after,
    );
  });

  /// Insert or update an event coming from a calendar account. [externalId]
  /// + [source] identify it on that account so sync makes no duplicates.
  Future<CalendarEvent> upsertEvent({
    String? id,
    required String title,
    required String day,
    int? startMinutes,
    int? endMinutes,
    bool allDay = false,
    String? timeZone,
    required String source,
    String? externalId,
    int reminderLeadMinutes = 0,
    String who = 'aurora',
    bool logChange = true,
  }) => db.transaction(() async {
    CalendarEvent? existing;
    if (id != null) {
      existing = await byId(id);
    } else if (externalId != null) {
      existing =
          await (db.select(db.calendarEvents)..where(
                (e) =>
                    e.source.equals(source) & e.externalId.equals(externalId),
              ))
              .getSingleOrNull();
    }
    final eid = existing?.id ?? id ?? newId();
    final now = ctx.clock().toUtc().toIso8601String();
    final row = CalendarEvent(
      id: eid,
      title: title,
      day: day,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      allDay: allDay,
      timeZone: timeZone,
      source: source,
      externalId: externalId,
      reminderLeadMinutes: reminderLeadMinutes,
      createdAtUtc: existing?.createdAtUtc ?? now,
      updatedAtUtc: now,
    );
    final target = 'event:$eid';
    final before = {target: await _snap.event(eid)};
    if (existing == null) {
      await db.into(db.calendarEvents).insert(row);
    } else {
      await (db.update(
        db.calendarEvents,
      )..where((e) => e.id.equals(eid))).write(row.toCompanion(false));
    }
    if (logChange) {
      final after = {target: await _snap.event(eid)};
      await _recorder.record(
        who: who,
        kind: 'calendar',
        summary: existing == null ? 'Added $title' : 'Edited $title',
        before: before,
        after: after,
      );
    }
    return row;
  });

  /// Deletes an event row. [logChange] false is for sync bookkeeping (a
  /// remote delete pulled in): it is not the user's history and is not undone.
  Future<void> deleteEvent(
    String eventId, {
    String who = 'user',
    bool logChange = true,
  }) => db.transaction(() async {
    final event = await byId(eventId);
    if (event == null) return;
    final before = {'event:$eventId': await _snap.event(eventId)};
    await (db.delete(
      db.calendarEvents,
    )..where((e) => e.id.equals(eventId))).go();
    if (!logChange) return;
    await _recorder.record(
      who: who,
      kind: 'calendar',
      summary: 'Deleted ${event.title}',
      before: before,
      after: <String, Object?>{'event:$eventId': null},
    );
  });
}
