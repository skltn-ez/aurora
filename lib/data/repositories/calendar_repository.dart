/// Calendar events synced from connected accounts.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

class CalendarRepository {
  CalendarRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  /// Events overlapping [fromDay]..[toDay].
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

  /// Upcoming timed events from today through [days] days.
  Stream<List<AgendaItem>> watchComingUp({int days = 14}) => watchTables(
    db,
    [db.calendarEvents],
    () async {
      final today = ctx.today();
      final to = addDays(today, days);
      final all = await db.select(db.calendarEvents).get();
      return all
          .where((e) => e.day.compareTo(today) >= 0 && e.day.compareTo(to) <= 0)
          .map(_toItem)
          .toList()
        ..sort((a, b) {
          final c = a.day.compareTo(b.day);
          if (c != 0) return c;
          return (a.startMinutes ?? 99999).compareTo(b.startMinutes ?? 99999);
        });
    },
  );

  AgendaItem _toItem(CalendarEvent e) => AgendaItem(
    key: 'event:${e.id}',
    title: e.title,
    day: e.day,
    isEvent: true,
    startMinutes: e.startMinutes,
    endMinutes: e.endMinutes,
    allDay: e.allDay,
    timeZone: e.timeZone,
    sourceAccount: e.source,
    eventId: e.id,
    reminderLeadMinutes: e.reminderLeadMinutes,
  );

  Future<CalendarEvent?> byId(String id) => (db.select(
    db.calendarEvents,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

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
