/// Calendar names for the Today package. A calendar row only stores the
/// phone's calendar id, a number, so the screens look the name up here.
/// lib/shell fills [calendarNamesProvider] from the names the calendars port
/// already knows. A numeric id is never shown.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Calendar id to display name. Empty until the shell connects it. Ids that
/// are not in the map read as "Calendar".
final calendarNamesProvider = StreamProvider<Map<String, String>>(
  (ref) => Stream<Map<String, String>>.value(const <String, String>{}),
);

/// Calendar id to its own ARGB colour, for the calendars that have one. The
/// shell connects it like the names.
final calendarColorsProvider = StreamProvider<Map<String, int>>(
  (ref) => Stream<Map<String, int>>.value(const <String, int>{}),
);

/// The name shown for calendar [id]: its name when known, otherwise
/// "Calendar". Never the raw id.
String calendarNameOf(String? id, Map<String, String> names) {
  if (id == null || id.isEmpty) return 'Calendar';
  final String? name = names[id]?.trim();
  return name == null || name.isEmpty ? 'Calendar' : name;
}

/// The calendars an event came from, as one line: `Study`, `Study and
/// Personal`, `Study, Personal and Work`, or `Study, Personal and 5 more`.
/// Names repeat once, and are listed in alphabetical order.
String calendarNamesText(Iterable<String> ids, Map<String, String> names) {
  final List<String> distinct =
      <String>{for (final String id in ids) calendarNameOf(id, names)}.toList()
        ..sort(
          (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
        );
  if (distinct.isEmpty) return 'Calendar';
  if (distinct.length == 1) return distinct.first;
  if (distinct.length <= 3) {
    final String head = distinct.sublist(0, distinct.length - 1).join(', ');
    return '$head and ${distinct.last}';
  }
  final int more = distinct.length - 2;
  return '${distinct[0]}, ${distinct[1]} and $more more';
}
