/// Text helpers for the Insights charts: day names and the "last week" range.
library;

import '../../data/data.dart';
import '../money/money_format.dart';

const List<String> insightWeekdayShort = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> insightWeekdayLong = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// `Tuesday` for a `yyyy-MM-dd` day key.
String insightWeekdayName(String day) => insightWeekdayLong[weekdayOf(day)];

/// `Tue` for a `yyyy-MM-dd` day key.
String insightWeekdayShortName(String day) =>
    insightWeekdayShort[weekdayOf(day)];

/// `1,980` style grouping for chart labels.
String groupedNum(num n) => n.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (Match m) => ',',
);

/// The header line under "Insights": `Last week, 14 to 20 December`, or with
/// both months when the week crosses one.
String insightWeekLabel(String from, String to) {
  final ({int year, int month, int day}) a = parseDay(from);
  final ({int year, int month, int day}) b = parseDay(to);
  if (a.month == b.month && a.year == b.year) {
    return 'Last week, ${a.day} to ${b.day} ${monthNames[b.month - 1]}';
  }
  return 'Last week, ${a.day} ${monthNames[a.month - 1]} to '
      '${b.day} ${monthNames[b.month - 1]}';
}

/// `Mon 2, Tue 0, ...` summary for screen-reader chart descriptions.
String insightWeekSummary(
  List<String> days,
  List<num> values, {
  bool group = true,
}) {
  return <String>[
    for (var i = 0; i < days.length; i++)
      '${insightWeekdayShortName(days[i])} '
          '${group ? groupedNum(values[i]) : '${values[i]}'}',
  ].join(', ');
}
