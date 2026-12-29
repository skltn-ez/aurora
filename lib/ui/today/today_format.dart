/// Text formatting for the Today package: money, calories, greetings and the
/// "What's next" countdown. Amounts stay integer minor units until display.
library;

import '../../data/data.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';

/// `Rs 1,450` / `$1,450.50` style money text, matching the Money page.
String moneyText(int minor, {String currency = 'Rs'}) {
  final bool negative = minor < 0;
  final int abs = minor.abs();
  final int major = abs ~/ 100;
  final int rest = abs % 100;
  final String grouped = major.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match m) => ',',
  );
  final String amount = rest == 0
      ? grouped
      : '$grouped.${rest.toString().padLeft(2, '0')}';
  final String prefix = currency == 'Rs' ? 'Rs ' : currency;
  return '${negative ? '-' : ''}$prefix$amount';
}

/// Rounded, thousands-grouped calorie count: `2,100`.
String kcalText(double kcal) {
  final int n = kcal.round();
  final bool negative = n < 0;
  final String digits = n.abs().toString();
  final String grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match m) => ',',
  );
  return '${negative ? '-' : ''}$grouped';
}

/// Time-of-day greeting and its turn-taking live in `greetings.dart`.

/// The pill on the "What's next" card: `In 25 min`, `In 2 hours`, or the
/// day name for later items.
String whatsNextAhead(
  AgendaItem item, {
  required AppClock clock,
  required String zone,
}) {
  final String today = clock.today();
  if (item.day != today) return dayLabel(item.day, today: today);
  final int? start = item.startMinutes;
  if (start == null) return '';
  final DateTime at = resolveLocal(
    item.timeZone ?? zone,
    item.day,
    start,
    clock.zones,
  );
  int wait = at.difference(clock.now().toUtc()).inMinutes;
  if (wait < 0) wait = 0;
  if (wait == 0) return 'Now';
  if (wait < 60) return 'In $wait min';
  final int hours = (wait / 60).round();
  return 'In $hours hour${wait < 90 ? '' : 's'}';
}

/// A place as it fits in a list row: the part before the first comma or line
/// break, or "Online" for a link. Null when there is no place.
String? shortPlace(String? place) {
  final String text = place?.trim() ?? '';
  if (text.isEmpty) return null;
  if (webLinkIn(text) == text) return 'Online';
  final String first = text.split(RegExp(r'[,\n]')).first.trim();
  return first.isEmpty ? text : first;
}

/// The first https link in [text], without the punctuation that follows it.
String? webLinkIn(String? text) {
  final String? raw = RegExp(r'https://[^\s<>"]+')
      .firstMatch(text ?? '')
      ?.group(0)
      ?.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');
  final Uri? uri = raw == null ? null : Uri.tryParse(raw);
  return uri == null || uri.host.isEmpty ? null : raw;
}

/// The muted line under the "What's next" title. An event shows its time span
/// and the calendars it came from, by name.
String whatsNextSub(
  AgendaItem item, {
  required Map<String, Setting> settings,
  Map<String, String> names = const <String, String>{},
}) {
  final int? start = item.startMinutes;
  if (start == null) return '';
  if (item.isEvent) {
    final ids = item.sourceCalendarIds.isNotEmpty
        ? item.sourceCalendarIds
        : <String>[item.sourceAccount ?? ''];
    return <String>[
      eventSpan(item),
      ?shortPlace(item.location),
      calendarNamesText(ids, names),
    ].join(', ');
  }
  return '${clockText(start)}, task';
}

/// `Then Call the dentist at 10:00 am` for the second same-day item.
String whatsNextThen(AgendaItem item) =>
    'Then ${item.title} at ${clockText(item.startMinutes ?? 0)}';
