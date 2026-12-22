import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';

import '../../data/helpers.dart';

/// One event as the provider stores it (the "master" row).
class FakeProviderEvent {
  FakeProviderEvent({
    required this.id,
    required this.calendarId,
    required this.title,
    this.description,
    this.allDay = false,
    required this.startMs,
    required this.endMs,
    this.timeZone,
    this.rrule,
  });

  final int id;
  String calendarId;
  String title;
  String? description;
  bool allDay;
  int startMs;
  int endMs;
  String? timeZone;
  String? rrule;

  /// True when the event has attendees (a guest list).
  bool guests = false;

  /// EVENT_LOCATION of the event.
  String? location;

  /// Reminder offsets in minutes before the start.
  List<int> reminders = const [];

  /// For an exception row: the series it changes and the original begin.
  int? originalId;
  int? originalBeginMs;
}

/// A fake CalendarContract provider: stores master events, expands
/// instances for readEvents (daily and weekly BYDAY rules), and records
/// every write so tests can assert on them.
class FakeCalendarNative implements CalendarNative {
  FakeCalendarNative(this.calendars, {ZoneResolver? zones})
    : zones = zones ?? const UtcZoneResolver();

  final List<NativeCalendar> calendars;

  /// Zone resolver used to expand recurring events that carry an
  /// EVENT_TIMEZONE, like the real provider does.
  final ZoneResolver zones;
  String permission = 'granted';
  final Map<int, FakeProviderEvent> events = {};
  int nextId = 100;

  final List<EventWrite> inserts = [];
  final List<(int, EventWrite)> updates = [];
  final List<int> deletes = [];

  /// Total provider write calls (inserts + updates + deletes) so far.
  int writeCalls = 0;

  /// When set, the write call with this 1-based number throws instead of
  /// applying, simulating a provider error in the middle of a sync.
  int? failOnWrite;

  void _maybeFail() {
    writeCalls++;
    if (failOnWrite == writeCalls) {
      throw StateError('provider error on write $writeCalls');
    }
  }

  NativeCalendar cal(
    String id, {
    String name = 'Calendar',
    String account = 'test',
    bool writable = true,
    bool primary = false,
  }) => NativeCalendar(
    id: id,
    accountName: account,
    accountType: 'test',
    displayName: name,
    color: null,
    writable: writable,
    primary: primary,
  );

  int addEvent({
    required String calendarId,
    required String title,
    String? description,
    bool allDay = false,
    required int startMs,
    required int endMs,
    String? timeZone,
    String? rrule,
  }) {
    final id = nextId++;
    events[id] = FakeProviderEvent(
      id: id,
      calendarId: calendarId,
      title: title,
      description: description,
      allDay: allDay,
      startMs: startMs,
      endMs: endMs,
      timeZone: timeZone,
      rrule: rrule,
    );
    return id;
  }

  FakeProviderEvent? eventOf(int id) => events[id];

  /// True when occurrence [beginMs] of series [seriesId] is cancelled or
  /// replaced by an exception row.
  bool _replaced(int seriesId, int beginMs) =>
      (cancelledBegins[seriesId]?.contains(beginMs) ?? false) ||
      events.values.any(
        (x) => x.originalId == seriesId && x.originalBeginMs == beginMs,
      );

  @override
  Future<String> permissionState() async => permission;

  @override
  Future<List<NativeCalendar>> listCalendars() async => calendars;

  @override
  Future<List<NativeEventInstance>> readEvents({
    required List<String> calendarIds,
    required int fromMs,
    required int toMs,
  }) async {
    final wanted = calendarIds.toSet();
    final out = <NativeEventInstance>[];
    for (final e in events.values) {
      if (!wanted.contains(e.calendarId)) continue;
      for (final (begin, end) in _expand(e, fromMs, toMs)) {
        // A cancelled or edited occurrence is not shown from the series.
        if (e.rrule != null && _replaced(e.id, begin)) continue;
        out.add(
          NativeEventInstance(
            calendarId: e.calendarId,
            eventId: e.id,
            beginMs: begin,
            endMs: end,
            originalEventId: e.originalId,
            originalBeginMs: e.originalBeginMs,
            title: e.title,
            description: e.description,
            location: e.location,
            allDay: e.allDay,
            timeZone: e.timeZone,
            rrule: e.rrule,
            masterStartMs: e.startMs,
            // Like Android: a series has DURATION and no DTEND.
            masterEndMs: e.rrule == null ? e.endMs : null,
            masterDurationMs: e.rrule == null ? null : e.endMs - e.startMs,
            guests: e.guests,
            reminderMinutes: e.reminders,
          ),
        );
      }
    }
    out.sort((a, b) => a.beginMs.compareTo(b.beginMs));
    // One-shot: lets a test change the provider after this read, so the
    // pulled data is stale by the time Aurora writes.
    final hook = afterRead;
    afterRead = null;
    hook?.call(this);
    return out;
  }

  /// Runs once after the next readEvents call returns (see above).
  void Function(FakeCalendarNative)? afterRead;

  @override
  Future<NativeEventInstance?> readEvent(int eventId) async {
    final e = events[eventId];
    if (e == null) return null;
    return NativeEventInstance(
      calendarId: e.calendarId,
      eventId: e.id,
      beginMs: e.startMs,
      endMs: e.endMs,
      title: e.title,
      description: e.description,
      location: e.location,
      allDay: e.allDay,
      timeZone: e.timeZone,
      rrule: e.rrule,
      masterStartMs: e.startMs,
      masterEndMs: e.rrule == null ? e.endMs : null,
      masterDurationMs: e.rrule == null ? null : e.endMs - e.startMs,
      guests: e.guests,
      reminderMinutes: e.reminders,
      originalEventId: e.originalId,
      originalBeginMs: e.originalBeginMs,
    );
  }

  /// Occurrence (begin,end) pairs of [e] overlapping [fromMs]..[toMs].
  List<(int, int)> _expand(FakeProviderEvent e, int fromMs, int toMs) {
    final duration = e.endMs - e.startMs;
    bool overlaps(int begin) => begin < toMs && begin + duration > fromMs;
    if (e.rrule == null) {
      return overlaps(e.startMs) ? [(e.startMs, e.endMs)] : [];
    }
    final out = <(int, int)>[];
    final byDay = RegExp(r'BYDAY=([^;]+)')
        .firstMatch(e.rrule!)
        ?.group(1)
        ?.split(',');
    final weekly = e.rrule!.contains('FREQ=WEEKLY');
    if (e.timeZone != null) {
      return _expandInZone(e, fromMs, toMs, byDay, weekly);
    }
    final stepDays = weekly ? 7 : 1;
    // Walk day by week (or day by day) from DTSTART; BYDAY filters weekdays.
    var dayMs = _dayStart(e.startMs);
    final limit = e.startMs + 370 * 86400000;
    var guard = 0;
    while (dayMs < toMs && dayMs < limit && guard++ < 3000) {
      final weekday = DateTime.fromMillisecondsSinceEpoch(
        dayMs,
        isUtc: true,
      ).weekday;
      final code = const [
        'MO',
        'TU',
        'WE',
        'TH',
        'FR',
        'SA',
        'SU',
      ][weekday - 1];
      final allowed = byDay == null || byDay.contains(code);
      if (allowed) {
        // For WEEKLY without BYDAY keep the anchor weekday only.
        final keep = weekly && byDay == null
            ? DateTime.fromMillisecondsSinceEpoch(
                    e.startMs,
                    isUtc: true,
                  ).weekday ==
                  weekday
            : true;
        if (keep) {
          final begin = e.startMs + (dayMs - _dayStart(e.startMs));
          if (begin >= e.startMs && overlaps(begin)) {
            out.add((begin, begin + duration));
          }
        }
      }
      dayMs += stepDays * 86400000;
    }
    return out;
  }

  /// Recurrence expansion for events that carry EVENT_TIMEZONE: the wall
  /// clock time is preserved in that zone across offset changes, the way
  /// the real provider expands instances.
  List<(int, int)> _expandInZone(
    FakeProviderEvent e,
    int fromMs,
    int toMs,
    List<String>? byDay,
    bool weekly,
  ) {
    final tz = e.timeZone!;
    final duration = e.endMs - e.startMs;
    bool overlaps(int begin) => begin < toMs && begin + duration > fromMs;
    final startUtc = DateTime.fromMillisecondsSinceEpoch(
      e.startMs,
      isUtc: true,
    );
    var day = dayInZone(startUtc, tz, zones);
    final tod = minuteOfDayInZone(startUtc, tz, zones);
    final anchorWeekday = weekdayOf(day);
    final toDay = addDays(
      dayInZone(
        DateTime.fromMillisecondsSinceEpoch(toMs, isUtc: true),
        tz,
        zones,
      ),
      1,
    );
    const codes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    final out = <(int, int)>[];
    var guard = 0;
    while (day.compareTo(toDay) <= 0 && guard++ < 4000) {
      final wd = weekdayOf(day);
      final allowed = byDay == null
          ? (!weekly || wd == anchorWeekday)
          : byDay.contains(codes[wd]);
      if (allowed) {
        final begin = resolveLocal(tz, day, tod, zones).millisecondsSinceEpoch;
        if (begin >= e.startMs && overlaps(begin)) {
          out.add((begin, begin + duration));
        }
      }
      day = addDays(day, 1);
    }
    return out;
  }

  static int _dayStart(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    return DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch;
  }

  @override
  Future<int> insertEvent(EventWrite write) async {
    _maybeFail();
    final cols = write.toMap();
    _checkColumns(cols, null);
    inserts.add(write);
    final id = nextId++;
    final e = FakeProviderEvent(
      id: id,
      calendarId: write.calendarId,
      title: write.title,
      startMs: write.startMs,
      endMs: write.endMs,
    );
    events[id] = e;
    _apply(cols, e);
    return id;
  }

  @override
  Future<void> updateEvent(
    int eventId,
    EventWrite write, {
    bool updateRule = false,
  }) async {
    _maybeFail();
    final e = events[eventId];
    if (e == null) return;
    final cols = write.toUpdateMap(updateRule: updateRule);
    _checkColumns(cols, e);
    updates.add((eventId, write));
    _apply(cols, e);
  }

  /// Android's rules for one write, applied to the row as it would be
  /// after the write ([existing] is null for an insert). Throws the same
  /// refusals the provider gives: dtend for one-off events, duration for
  /// recurring ones, an eventTimezone always (UTC for all-day), no end
  /// before the start.
  static void _checkColumns(
    Map<String, Object?> cols,
    FakeProviderEvent? existing,
  ) {
    bool has(String k) => cols.containsKey(k);
    final start = has('dtstart') ? cols['dtstart'] as int? : existing?.startMs;
    final rrule = has('rrule') ? cols['rrule'] as String? : existing?.rrule;
    final tz = has('eventTimezone')
        ? cols['eventTimezone'] as String?
        : existing?.timeZone;
    final allDay = has('allDay')
        ? cols['allDay'] == true
        : (existing?.allDay ?? false);
    final dtendSet = has('dtend')
        ? cols['dtend'] != null
        : existing != null && existing.rrule == null;
    final durationSet = has('duration')
        ? cols['duration'] != null
        : existing != null && existing.rrule != null;
    if (start == null) throw StateError('no DTSTART');
    if (tz == null || tz.isEmpty) throw StateError('no EVENT_TIMEZONE');
    if (allDay && tz != 'UTC') throw StateError('all-day needs UTC');
    if (rrule != null) {
      if (dtendSet) throw StateError('RRULE with DTEND');
      if (!durationSet) throw StateError('RRULE without DURATION');
    } else {
      if (durationSet) throw StateError('DURATION without RRULE');
      if (!dtendSet) throw StateError('no DTEND');
    }
    if (dtendSet) {
      final end = cols['dtend'] as int? ?? existing!.endMs;
      if (end < start) throw StateError('DTEND before DTSTART');
    }
  }

  /// Applies already-checked columns to [e].
  static void _apply(Map<String, Object?> cols, FakeProviderEvent e) {
    final oldDuration = e.endMs - e.startMs;
    if (cols.containsKey('location')) e.location = cols['location'] as String?;
    if (cols.containsKey('reminderMinutes')) {
      e.reminders = [for (final m in cols['reminderMinutes'] as List) m as int];
    }
    if (cols.containsKey('title')) e.title = cols['title'] as String;
    if (cols.containsKey('description')) {
      e.description = cols['description'] as String?;
    }
    if (cols.containsKey('allDay')) e.allDay = cols['allDay'] == true;
    if (cols.containsKey('dtstart')) e.startMs = cols['dtstart'] as int;
    if (cols.containsKey('eventTimezone')) {
      e.timeZone = cols['eventTimezone'] as String?;
    }
    if (cols.containsKey('rrule')) e.rrule = cols['rrule'] as String?;
    final dtend = cols['dtend'] as int?;
    final duration = cols['duration'] as String?;
    if (dtend != null) {
      e.endMs = dtend;
    } else if (duration != null) {
      final secs = int.parse(
        RegExp(r'PT(\d+)S').firstMatch(duration)!.group(1)!,
      );
      e.endMs = e.startMs + secs * 1000;
    } else if (e.rrule != null) {
      e.endMs = e.startMs + oldDuration;
    }
  }

  @override
  Future<void> deleteEvent(int eventId) async {
    _maybeFail();
    deletes.add(eventId);
    events.remove(eventId);
  }

  /// Series occurrences cancelled with an exception row (STATUS_CANCELED),
  /// per series id: the original begin of each cancelled occurrence.
  final Map<int, Set<int>> cancelledBegins = {};

  /// `(seriesId, originalBeginMs)` for each occurrence cancelled.
  final List<(int, int)> occurrenceCancels = [];

  /// `(seriesId, originalBeginMs, write)` for each occurrence edited. The
  /// edit is an exception row of its own, returned by readEvents with
  /// `originalEventId` set, as CalendarContract does.
  final List<(int, int, EventWrite)> occurrenceEdits = [];

  /// Cancels one occurrence of a series. Never touches the series itself.
  @override
  Future<void> deleteOccurrence(
    int eventId,
    int originalBeginMs, {
    required bool allDay,
  }) async {
    _maybeFail();
    final master = events[eventId];
    if (master == null) return;
    if (master.rrule == null) throw StateError('not a recurring event');
    occurrenceCancels.add((eventId, originalBeginMs));
    cancelledBegins.putIfAbsent(eventId, () => {}).add(originalBeginMs);
  }

  /// Edits one occurrence of a series as an exception row. Returns the new
  /// exception's `Events._ID`. Refused like any insert: an exception row is
  /// not recurring, so it needs DTEND and an eventTimezone.
  @override
  Future<int> updateOccurrence(
    int eventId,
    int originalBeginMs,
    EventWrite write, {
    required bool originalAllDay,
  }) async {
    _maybeFail();
    final master = events[eventId];
    if (master == null) throw StateError('no series $eventId');
    if (master.rrule == null) throw StateError('not a recurring event');
    final cols = write.toMap();
    _checkColumns(cols, null);
    final id = nextId++;
    final e =
        FakeProviderEvent(
            id: id,
            calendarId: master.calendarId,
            title: write.title,
            startMs: write.startMs,
            endMs: write.endMs,
          )
          ..originalId = eventId
          ..originalBeginMs = originalBeginMs;
    events[id] = e;
    _apply(cols, e);
    occurrenceEdits.add((eventId, originalBeginMs, write));
    return id;
  }
}

/// UTC millis helpers for building provider events in tests.
int utcMs(int y, int m, int d, [int hh = 0, int mm = 0]) =>
    DateTime.utc(y, m, d, hh, mm).millisecondsSinceEpoch;

/// Choose calendars, and optionally the home one, as the user does in the
/// calendar settings. Without a choice Aurora only reads.
Future<void> chooseCalendars(Env env, List<String> ids, {String? home}) async {
  await env.settings.setString(calendarSelectionKey, jsonEncode(ids));
  if (home != null) {
    await env.settings.setString(SettingKeys.calendarHome, home);
  }
}

/// Build a [CalendarSync] over [env]'s database and [native].
CalendarSync syncOf(Env env, FakeCalendarNative native) =>
    CalendarSync(db: env.db, ctx: env.ctx, native: native);

/// Change-log rows of kind 'calendar' or 'habit' for flood checks.
Future<int> changeLogCount(Env env, {String? kind}) async {
  final rows = await env.db.select(env.db.changeLogs).get();
  if (kind == null) return rows.length;
  return rows.where((r) => r.kind == kind).length;
}

Future<List<CalendarEvent>> allEvents(Env env) =>
    env.db.select(env.db.calendarEvents).get();
