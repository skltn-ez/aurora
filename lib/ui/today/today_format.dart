/// Text formatting for the Today package: money, calories, greetings and the
/// "What's next" countdown. Amounts stay integer minor units until display.
library;

import '../../data/data.dart';
import 'agenda_data.dart';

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

/// Time-of-day greeting. The design personalises with a name when one is
/// set; there is no name setting yet, so the greeting follows the clock.
String greetingFor(DateTime now) {
  final int h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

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
  if (wait < 60) return 'In $wait min';
  final int hours = (wait / 60).round();
  return 'In $hours hour${wait < 90 ? '' : 's'}';
}

/// The muted line under the "What's next" title.
String whatsNextSub(AgendaItem item, {required Map<String, Setting> settings}) {
  final int? start = item.startMinutes;
  if (start == null) return '';
  if (item.isEvent) {
    return '${eventSpan(item)}, ${sourceLabel(item.sourceAccount)}';
  }
  return '${clockText(start)}, task';
}

/// `Then Call the dentist at 10:00 am` for the second same-day item.
String whatsNextThen(AgendaItem item) =>
    'Then ${item.title} at ${clockText(item.startMinutes ?? 0)}';
