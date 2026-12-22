/// The native side of calendar sync, behind a small interface so tests can
/// fake it. On Android this is a MethodChannel into `CalendarChannel.kt`,
/// which reads and writes the CalendarContract provider on a background
/// thread. Nothing here trusts the Dart side: recurrence expansion happens
/// in the provider's Instances table, not in Dart.
library;

import 'package:flutter/services.dart';

/// One calendar (account) the provider knows about.
class NativeCalendar {
  const NativeCalendar({
    required this.id,
    required this.accountName,
    required this.accountType,
    required this.displayName,
    required this.color,
    required this.writable,
    required this.primary,
    this.visible = true,
  });

  /// `Calendars._id`, the stable key used everywhere else.
  final String id;
  final String accountName;
  final String accountType;
  final String displayName;

  /// ARGB color int, or null when the calendar has none.
  final int? color;

  /// True when this app may create/update/delete events in it.
  final bool writable;
  final bool primary;

  /// The phone shows this calendar. Hidden ones are listed with their switch
  /// off.
  final bool visible;
}

/// One occurrence of an event inside the queried window. Recurring events
/// arrive once per instance, all sharing [eventId]. Times are UTC
/// milliseconds; [timeZone] and [rrule] come from the master event.
class NativeEventInstance {
  const NativeEventInstance({
    required this.calendarId,
    required this.eventId,
    required this.beginMs,
    required this.endMs,
    required this.title,
    this.description,
    this.location,
    required this.allDay,
    this.timeZone,
    this.rrule,
    this.masterStartMs,
    this.masterEndMs,
    this.masterDurationMs,
    this.guests = false,
    this.reminderMinutes = const [],
    this.originalEventId,
    this.originalBeginMs,
  });

  final String calendarId;

  /// `Events._ID` of the master event. Shared by every instance of a
  /// recurring event, so it is NOT unique per row.
  final int eventId;

  /// UTC milliseconds.
  final int beginMs;
  final int endMs;
  final String title;
  final String? description;
  final String? location;
  final bool allDay;

  /// IANA zone of the event, null when the provider does not set one.
  final String? timeZone;

  /// RFC 5545 recurrence rule of the master event, null when none.
  final String? rrule;

  /// `Events.DTSTART`/`DTEND` of the master event (UTC millis). For
  /// recurring events these differ from [beginMs]/[endMs], which are the
  /// occurrence times.
  final int? masterStartMs;

  /// `Events.DTEND` of the master, null for recurring events (Android
  /// returns DURATION for those instead).
  final int? masterEndMs;

  /// `Events.DURATION` of the master in milliseconds, null when none.
  final int? masterDurationMs;

  /// True when the event has attendees. Such events are never moved.
  final bool guests;

  /// Reminder offsets of the master, in minutes before the start.
  final List<int> reminderMinutes;

  /// For an edited occurrence (an exception row): the series it belongs to
  /// and the original begin of the occurrence it replaces. Null otherwise.
  final int? originalEventId;
  final int? originalBeginMs;

  /// The master's end: DTEND, or DTSTART plus DURATION for recurring events.
  int? get masterEnd {
    if (masterEndMs != null) return masterEndMs;
    if (masterStartMs == null || masterDurationMs == null) return null;
    return masterStartMs! + masterDurationMs!;
  }
}

/// `Events.DURATION` text for a span, RFC 5545 `PT<seconds>S`.
String durationText(int startMs, int endMs) =>
    'PT${(endMs - startMs) ~/ 1000}S';

/// Fields for [CalendarNative.insertEvent] / [updateEvent]. Only the keys
/// present are written, so updates never clobber description or location.
/// The `Events` columns Aurora writes. Keys are the CalendarContract column
/// roles: `dtstart`, `dtend` (non-recurring only), `duration` (recurring
/// only), `eventTimezone` (always; `UTC` for all-day), `rrule`. Android
/// refuses any other combination, so the fake provider in the tests checks
/// exactly these keys. See CalendarContract.Events on developer.android.com.
class EventWrite {
  const EventWrite({
    required this.calendarId,
    required this.title,
    this.description,
    required this.allDay,
    required this.startMs,
    required this.endMs,
    this.timeZone,
    this.rrule,
    this.location,
    this.reminders = const [],
  });

  final String calendarId;
  final String title;
  final String? description;
  final bool allDay;

  /// UTC milliseconds. For all-day events these are UTC midnights.
  final int startMs;
  final int endMs;

  /// IANA zone. Null is sent as null, which the provider refuses.
  final String? timeZone;
  final String? rrule;

  /// EVENT_LOCATION. Only written on insert, so an update keeps it.
  final String? location;

  /// Reminder offsets in minutes before the start. Only written on insert.
  final List<int> reminders;

  Map<String, Object?> _timing() => {
    'dtstart': startMs,
    'eventTimezone': allDay ? 'UTC' : timeZone,
    if (rrule != null) ...{
      'rrule': rrule,
      'duration': durationText(startMs, endMs),
    } else
      'dtend': endMs,
  };

  /// Columns for an insert.
  Map<String, Object?> toMap() => {
    'calendarId': calendarId,
    'title': title,
    if (description != null) 'description': description,
    if (location != null) 'location': location,
    'reminderMinutes': reminders,
    'allDay': allDay,
    ..._timing(),
  };

  /// Columns for an update. Never touches DESCRIPTION or EVENT_LOCATION.
  /// With [updateRule] the recurrence is written too (task mirrors own
  /// their series outright); a rule is cleared by sending null for RRULE and
  /// DURATION and the end time as DTEND. Without it, DTEND is sent, which the
  /// provider refuses on a recurring event: a series is never edited this way.
  Map<String, Object?> toUpdateMap({bool updateRule = false}) => {
    'title': title,
    'allDay': allDay,
    'dtstart': startMs,
    'eventTimezone': allDay ? 'UTC' : timeZone,
    if (!updateRule) 'dtend': endMs,
    if (updateRule && rrule != null) ...{
      'rrule': rrule,
      'duration': durationText(startMs, endMs),
      'dtend': null,
    },
    if (updateRule && rrule == null) ...{
      'rrule': null,
      'duration': null,
      'dtend': endMs,
    },
  };
}

abstract interface class CalendarNative {
  /// 'granted' or 'denied' for read+write calendar permission.
  Future<String> permissionState();

  /// Every calendar on the phone, whatever account it belongs to (hidden ones
  /// included, with visible false).
  Future<List<NativeCalendar>> listCalendars();

  /// Event instances overlapping [fromMs]..[toMs] (UTC millis) in the
  /// given calendars, repeats expanded by the provider.
  Future<List<NativeEventInstance>> readEvents({
    required List<String> calendarIds,
    required int fromMs,
    required int toMs,
  });

  /// The provider's current state of one event, read again just before
  /// Aurora writes to or deletes it. For a series it is the master, with
  /// [NativeEventInstance.beginMs] set to DTSTART. Null when it is gone.
  Future<NativeEventInstance?> readEvent(int eventId);

  /// Insert an event; returns the new `Events._ID`.
  Future<int> insertEvent(EventWrite write);

  /// Update the given event's writable fields. [eventId] is `Events._ID`.
  /// [updateRule] also writes/clears RRULE — only for events Aurora owns
  /// outright (task mirrors); synced events keep their recurrence.
  Future<void> updateEvent(
    int eventId,
    EventWrite write, {
    bool updateRule = false,
  });

  /// Delete an event that is not a recurring series. Deleting a series
  /// removes every occurrence, so Aurora calls this only for one-off events
  /// and task mirrors.
  Future<void> deleteEvent(int eventId);

  /// Cancels one occurrence of series [eventId] (an exception row with
  /// STATUS_CANCELED, see CalendarContract.Events.CONTENT_EXCEPTION_URI). The
  /// other occurrences and the series itself are untouched.
  Future<void> deleteOccurrence(
    int eventId,
    int originalBeginMs, {
    required bool allDay,
  });

  /// Moves one occurrence of series [eventId] as an exception row. Returns
  /// the id of that exception event.
  Future<int> updateOccurrence(
    int eventId,
    int originalBeginMs,
    EventWrite write, {
    required bool originalAllDay,
  });
}

/// [CalendarNative] over the `com.skltn.aurora/calendar` MethodChannel.
class MethodChannelCalendarNative implements CalendarNative {
  MethodChannelCalendarNative({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('com.skltn.aurora/calendar');

  final MethodChannel channel;

  static const String _permission = 'permissionState';
  static const String _calendars = 'listCalendars';
  static const String _events = 'readEvents';
  static const String _insert = 'insertEvent';
  static const String _update = 'updateEvent';
  static const String _delete = 'deleteEvent';
  static const String _readEvent = 'readEvent';
  static const String _deleteOccurrence = 'deleteOccurrence';
  static const String _updateOccurrence = 'updateOccurrence';

  @override
  Future<String> permissionState() async =>
      await channel.invokeMethod<String>(_permission) ?? 'denied';

  @override
  Future<List<NativeCalendar>> listCalendars() async {
    final raw = await channel.invokeListMethod<Map<Object?, Object?>>(
      _calendars,
    );
    return [
      for (final m in raw ?? const <Map<Object?, Object?>>[])
        NativeCalendar(
          id: '${m['id']}',
          accountName: m['accountName'] as String? ?? '',
          accountType: m['accountType'] as String? ?? '',
          displayName: m['displayName'] as String? ?? '',
          color: m['color'] as int?,
          writable: m['writable'] == true,
          primary: m['primary'] == true,
          visible: m['visible'] != false,
        ),
    ];
  }

  @override
  Future<List<NativeEventInstance>> readEvents({
    required List<String> calendarIds,
    required int fromMs,
    required int toMs,
  }) async {
    final raw = await channel.invokeListMethod<Map<Object?, Object?>>(_events, {
      'calendarIds': calendarIds,
      'fromMs': fromMs,
      'toMs': toMs,
    });
    return [
      for (final m in raw ?? const <Map<Object?, Object?>>[]) _instanceOf(m),
    ];
  }

  static NativeEventInstance _instanceOf(Map<Object?, Object?> m) =>
      NativeEventInstance(
        calendarId: '${m['calendarId']}',
        eventId: (m['eventId'] as num?)?.toInt() ?? 0,
        beginMs: (m['beginMs'] as num?)?.toInt() ?? 0,
        endMs: (m['endMs'] as num?)?.toInt() ?? 0,
        title: m['title'] as String? ?? '',
        description: m['description'] as String?,
        location: m['location'] as String?,
        allDay: m['allDay'] == true,
        timeZone: m['timeZone'] as String?,
        rrule: m['rrule'] as String?,
        masterStartMs: (m['masterStartMs'] as num?)?.toInt(),
        masterEndMs: (m['masterEndMs'] as num?)?.toInt(),
        masterDurationMs: (m['masterDurationMs'] as num?)?.toInt(),
        originalEventId: (m['originalEventId'] as num?)?.toInt(),
        originalBeginMs: (m['originalBeginMs'] as num?)?.toInt(),
        guests: m['guests'] == true,
        reminderMinutes: [
          for (final r in (m['reminderMinutes'] as List?) ?? const [])
            (r as num).toInt(),
        ],
      );

  @override
  Future<NativeEventInstance?> readEvent(int eventId) async {
    final raw = await channel.invokeMapMethod<Object?, Object?>(
      _readEvent,
      eventId,
    );
    if (raw == null) return null;
    return _instanceOf(raw);
  }

  @override
  Future<int> insertEvent(EventWrite write) async =>
      (await channel.invokeMethod<int>(_insert, write.toMap())) ?? 0;

  @override
  Future<void> updateEvent(
    int eventId,
    EventWrite write, {
    bool updateRule = false,
  }) => channel.invokeMethod<void>(_update, {
    'eventId': eventId,
    ...write.toUpdateMap(updateRule: updateRule),
  });

  @override
  Future<void> deleteEvent(int eventId) =>
      channel.invokeMethod<void>(_delete, eventId);

  @override
  Future<void> deleteOccurrence(
    int eventId,
    int originalBeginMs, {
    required bool allDay,
  }) => channel.invokeMethod<void>(_deleteOccurrence, {
    'eventId': eventId,
    'originalBeginMs': originalBeginMs,
    'allDay': allDay,
  });

  @override
  Future<int> updateOccurrence(
    int eventId,
    int originalBeginMs,
    EventWrite write, {
    required bool originalAllDay,
  }) async =>
      (await channel.invokeMethod<int>(_updateOccurrence, {
        'eventId': eventId,
        'originalBeginMs': originalBeginMs,
        'originalAllDay': originalAllDay,
        ...write.toMap(),
      })) ??
      0;
}
