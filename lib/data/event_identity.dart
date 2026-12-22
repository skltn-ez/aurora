/// When two calendar rows are the same event, and how rows group into one
/// event. Pure functions: no database, no clock, no platform types.
///
/// Two rows are one event when their title (trimmed, case and repeated spaces
/// ignored), start instant, end instant and all-day flag are all equal. The
/// calendars they came from do not matter, so the same event in seven
/// calendars, or twice in one, is one event. Times are resolved with each
/// row's own time zone (or [defaultZone] when it has none), so the same
/// moment written in two zones is still one event.
///
/// All-day rows compare by their day and end, not by an instant, because an
/// all-day event belongs to a date rather than to a moment.
library;

import 'dart:convert';

import 'time.dart';

/// Minutes an event counts for when it has no end time.
const int defaultEventMinutes = 30;

/// The fields that decide whether two rows are one event. [startMinutes] and
/// [endMinutes] are wall-clock minutes from midnight of [day] in [timeZone].
class EventSpan {
  const EventSpan({
    required this.title,
    required this.day,
    this.startMinutes,
    this.endMinutes,
    this.allDay = false,
    this.timeZone,
  });

  final String title;
  final String day;
  final int? startMinutes;

  /// Minutes from midnight of [day] to the (exclusive) end; null when unknown.
  final int? endMinutes;
  final bool allDay;
  final String? timeZone;
}

/// The title as the identity sees it: trimmed, lower case, repeated spaces
/// collapsed to one.
String normalizedEventTitle(String title) =>
    title.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// The UTC instant of [minutes] past midnight of [day] in [zone]. Minutes past
/// 24 hours roll into the following days, so an overnight end is exact.
DateTime _instant(String zone, String day, int minutes, ZoneResolver zones) {
  final int days = minutes ~/ 1440;
  return resolveLocal(zone, addDays(day, days), minutes % 1440, zones);
}

String _zoneOf(EventSpan s, String defaultZone) {
  final String? z = s.timeZone;
  return z == null || z.isEmpty ? defaultZone : z;
}

/// Start instant of a timed row, UTC. A row without a start counts as midnight.
DateTime eventStartUtc(
  EventSpan s, {
  required ZoneResolver zones,
  required String defaultZone,
}) => _instant(_zoneOf(s, defaultZone), s.day, s.startMinutes ?? 0, zones);

/// End instant of a row, UTC. A timed row without an end counts as
/// [defaultEventMinutes] after its start. An all-day row without an end runs
/// to the end of its day.
DateTime eventEndUtc(
  EventSpan s, {
  required ZoneResolver zones,
  required String defaultZone,
}) {
  final String zone = _zoneOf(s, defaultZone);
  if (s.allDay) {
    return _instant(zone, s.day, s.endMinutes ?? 1440, zones);
  }
  final DateTime start = eventStartUtc(
    s,
    zones: zones,
    defaultZone: defaultZone,
  );
  final int? end = s.endMinutes;
  if (end == null) {
    return start.add(const Duration(minutes: defaultEventMinutes));
  }
  return _instant(zone, s.day, end, zones);
}

/// The identity key: equal exactly when two rows are the same event.
String sameEventKey(
  EventSpan s, {
  required ZoneResolver zones,
  required String defaultZone,
}) {
  final String title = normalizedEventTitle(s.title);
  if (s.allDay) {
    return jsonEncode(<Object>['day', title, s.day, s.endMinutes ?? -1]);
  }
  final int start = eventStartUtc(
    s,
    zones: zones,
    defaultZone: defaultZone,
  ).millisecondsSinceEpoch;
  final int end = eventEndUtc(
    s,
    zones: zones,
    defaultZone: defaultZone,
  ).millisecondsSinceEpoch;
  return jsonEncode(<Object>['time', title, start, end]);
}

/// True once the event has ended by [now]. An event that has started but not
/// ended is not over.
bool eventIsOver(
  EventSpan s, {
  required DateTime now,
  required ZoneResolver zones,
  required String defaultZone,
}) => !eventEndUtc(
  s,
  zones: zones,
  defaultZone: defaultZone,
).isAfter(now.toUtc());

/// Groups items that are one event. Each group is sorted by [idOf], and the
/// groups by their identity key, so the result does not depend on the order
/// of [items]. Every item is in exactly one group.
List<List<T>> groupSameEvents<T>(
  Iterable<T> items, {
  required EventSpan Function(T) spanOf,
  required String Function(T) idOf,
  required ZoneResolver zones,
  required String defaultZone,
}) {
  final Map<String, List<T>> byKey = <String, List<T>>{};
  for (final T item in items) {
    final String key = sameEventKey(
      spanOf(item),
      zones: zones,
      defaultZone: defaultZone,
    );
    byKey.putIfAbsent(key, () => <T>[]).add(item);
  }
  final List<String> keys = byKey.keys.toList()..sort();
  return <List<T>>[
    for (final String key in keys)
      byKey[key]!..sort((T a, T b) => idOf(a).compareTo(idOf(b))),
  ];
}
