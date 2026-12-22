/// Clock and wall-time helpers for Aurora's data layer.
///
/// Calendar days are stored as `yyyy-MM-dd` text in the zone the thing belongs
/// to. Moments are stored as UTC ISO-8601 text plus the IANA zone name, so a
/// 9:00 reminder stays 9:00 local when the user travels or the clocks change.
library;

/// Everything a repository needs to know "now": the clock, the zone resolver
/// and the IANA name of the device's local zone.
class AppClock {
  const AppClock({
    required this.clock,
    this.zones = const UtcZoneResolver(),
    this.zoneName = 'UTC',
  });

  final Clock clock;
  final ZoneResolver zones;

  /// IANA name of the zone [clock] returns local time in.
  final String zoneName;

  /// Current local time.
  DateTime now() => clock();

  /// Today's `yyyy-MM-dd` in the local zone.
  String today() => dayKey(clock());
}

/// Returns the current local time. Inject a fixed clock in tests.
typedef Clock = DateTime Function();

/// Knows the UTC offset of an IANA time zone at a given instant.
///
/// The app wires the real tz database (package:timezone) into this on device;
/// tests use a scripted resolver. [UtcZoneResolver] is the fallback.
abstract class ZoneResolver {
  const ZoneResolver();

  /// Offset of [zone] at the UTC instant [utc], in minutes
  /// (e.g. 345 for Asia/Kathmandu, -300 for US Eastern standard time).
  int offsetMinutes(String zone, DateTime utc);
}

/// Treats every zone as UTC. Deterministic default for tests and tooling.
class UtcZoneResolver extends ZoneResolver {
  const UtcZoneResolver();

  @override
  int offsetMinutes(String zone, DateTime utc) => 0;
}

/// UTC offset in minutes for a fixed-offset zone like `UTC+5:45`.
class FixedOffsetZoneResolver extends ZoneResolver {
  const FixedOffsetZoneResolver(this.offsets);

  /// zone name -> offset in minutes.
  final Map<String, int> offsets;

  @override
  int offsetMinutes(String zone, DateTime utc) => offsets[zone] ?? 0;
}

String two(int n) => n.toString().padLeft(2, '0');

/// `yyyy-MM-dd` for a local [DateTime]'s calendar day.
String dayKey(DateTime local) =>
    '${local.year}-${two(local.month)}-${two(local.day)}';

/// Parse a `yyyy-MM-dd` day key. Throws [FormatException] on bad input.
({int year, int month, int day}) parseDay(String key) {
  final parts = key.split('-');
  if (parts.length != 3) throw FormatException('bad day key: $key');
  return (
    year: int.parse(parts[0]),
    month: int.parse(parts[1]),
    day: int.parse(parts[2]),
  );
}

bool isValidDayKey(String key) {
  try {
    final p = parseDay(key);
    final d = DateTime.utc(p.year, p.month, p.day);
    return d.year == p.year &&
        d.month == p.month &&
        d.day == p.day &&
        key.length == 10;
  } on FormatException {
    return false;
  }
}

/// The `yyyy-MM-dd` day [days] after (or before, when negative) [key].
String addDays(String key, int days) {
  final p = parseDay(key);
  final d = DateTime.utc(p.year, p.month, p.day).add(Duration(days: days));
  return dayKey(d);
}

/// Days from [from] to [to] (to - from), both `yyyy-MM-dd`.
int daysBetween(String from, String to) {
  final a = parseDay(from);
  final b = parseDay(to);
  final da = DateTime.utc(a.year, a.month, a.day);
  final db = DateTime.utc(b.year, b.month, b.day);
  return db.difference(da).inDays;
}

/// ISO weekday of a `yyyy-MM-dd` day: 0 = Monday .. 6 = Sunday.
int weekdayOf(String key) {
  final p = parseDay(key);
  // DateTime.utc: 1 = Monday .. 7 = Sunday.
  return (DateTime.utc(p.year, p.month, p.day).weekday - 1) % 7;
}

int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

String monthKey(String day) => day.substring(0, 7);

/// `H:MM am/pm` for a minute-of-day, matching the design's clock text.
String clockText(int minuteOfDay) {
  final m = ((minuteOfDay % 1440) + 1440) % 1440;
  final h = m ~/ 60;
  final mm = two(m % 60);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$mm ${h < 12 ? 'am' : 'pm'}';
}

/// Resolve a wall-clock time (a `yyyy-MM-dd` day plus minute-of-day in [zone])
/// to the UTC instant. Two offset lookups keep DST boundaries right: the wall
/// time always lands on the same local minute, so a 9:00 stays 9:00.
DateTime resolveLocal(
  String zone,
  String day,
  int minuteOfDay,
  ZoneResolver zones,
) {
  final p = parseDay(day);
  final naive = DateTime.utc(
    p.year,
    p.month,
    p.day,
    minuteOfDay ~/ 60,
    minuteOfDay % 60,
  );
  var offset = zones.offsetMinutes(zone, naive);
  var utc = naive.subtract(Duration(minutes: offset));
  final refined = zones.offsetMinutes(zone, utc);
  if (refined != offset) {
    offset = refined;
    utc = naive.subtract(Duration(minutes: offset));
    // One more pass in case the refined guess crossed the boundary again.
    final again = zones.offsetMinutes(zone, utc);
    if (again != offset) {
      utc = naive.subtract(Duration(minutes: again));
    }
  }
  return utc;
}

/// The `yyyy-MM-dd` calendar day of [utc] as seen in [zone].
String dayInZone(DateTime utc, String zone, ZoneResolver zones) {
  final local = utc.add(Duration(minutes: zones.offsetMinutes(zone, utc)));
  return dayKey(local);
}

/// Minute-of-day of [utc] as seen in [zone] (0..1439).
int minuteOfDayInZone(DateTime utc, String zone, ZoneResolver zones) {
  final local = utc.add(Duration(minutes: zones.offsetMinutes(zone, utc)));
  return local.hour * 60 + local.minute;
}

/// Task repeat rules, stored as text: '' never, 'day' daily, 'weekday'
/// Monday to Friday, 'week' every week on the anchor day's weekday.
enum RepeatRule { never, daily, weekdays, weekly }

RepeatRule repeatFromString(String value) => switch (value) {
  'day' => RepeatRule.daily,
  'weekday' => RepeatRule.weekdays,
  'week' => RepeatRule.weekly,
  _ => RepeatRule.never,
};

String repeatToString(RepeatRule rule) => switch (rule) {
  RepeatRule.daily => 'day',
  RepeatRule.weekdays => 'weekday',
  RepeatRule.weekly => 'week',
  RepeatRule.never => '',
};

/// Does a repeating task anchored on [anchorDay] occur on [day]?
/// Days before the anchor never occur.
bool occursOn(RepeatRule rule, String anchorDay, String day) {
  if (daysBetween(anchorDay, day) < 0) return false;
  return switch (rule) {
    RepeatRule.never => day == anchorDay,
    RepeatRule.daily => true,
    RepeatRule.weekdays => weekdayOf(day) <= 4,
    RepeatRule.weekly => weekdayOf(day) == weekdayOf(anchorDay),
  };
}

/// Iterate the days in [fromDay]..[toDay] (inclusive) on which [rule]
/// anchored at [anchorDay] occurs.
List<String> occurrenceDays(
  RepeatRule rule,
  String anchorDay,
  String fromDay,
  String toDay,
) {
  final out = <String>[];
  var d = fromDay.compareTo(anchorDay) < 0 ? anchorDay : fromDay;
  while (d.compareTo(toDay) <= 0) {
    if (occursOn(rule, anchorDay, d)) out.add(d);
    d = addDays(d, 1);
  }
  return out;
}
