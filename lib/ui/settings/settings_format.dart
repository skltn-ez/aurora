/// Small text helpers for the Settings pages: grouped numbers, clock times
/// and "2 min ago" labels.
library;

import '../../data/data.dart';

/// `2,100` — the design's thousands grouping.
String fmtInt(int n) => n.abs().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (Match m) => ',',
);

/// `9:00 am` for a minute-of-day, matching [clockText] in the data layer.
String settingsClock(int minuteOfDay) => clockText(minuteOfDay);

/// `checked today`, `checked yesterday` or `checked 3 days ago`, for the
/// Updates row. Empty when the last check time is unknown.
String settingsCheckedLabel(DateTime? checkedAt, DateTime now) {
  if (checkedAt == null) return '';
  final DateTime local = checkedAt.toLocal();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime day = DateTime(local.year, local.month, local.day);
  final int days = today.difference(day).inDays;
  if (days <= 0) return 'checked today';
  if (days == 1) return 'checked yesterday';
  return 'checked $days days ago';
}

/// `Version 0.1.9, checked today`, or just `Version 0.1.9` before any check.
String settingsVersionLabel(String version, DateTime? checkedAt, DateTime now) {
  final String checked = settingsCheckedLabel(checkedAt, now);
  return checked.isEmpty ? 'Version $version' : 'Version $version, $checked';
}

/// `<look> colours, light` / `dark` / `match phone`.
String settingsAppearanceLabel(String lookName, String theme) {
  final String mode = switch (theme) {
    'light' => 'light',
    'dark' => 'dark',
    _ => 'match phone',
  };
  return '$lookName colours, $mode';
}

/// `1 task, 1 habit` for ones, plural otherwise.
String settingsDataLabel(int tasks, int habits) =>
    '$tasks ${tasks == 1 ? 'task' : 'tasks'}, '
    '$habits ${habits == 1 ? 'habit' : 'habits'}';

/// `Not tracking`, `No changes yet`, `1 change in the last 7 days`, or the
/// number of changes.
String settingsAnalyticsLabel({required bool tracking, required int total}) {
  if (!tracking) return 'Not tracking';
  if (total == 0) return 'No changes yet';
  if (total == 1) return '1 change in the last 7 days';
  return '$total changes in the last 7 days';
}

/// `Quiet 10:00 pm to 7:00 am`, or `No quiet hours`.
String settingsQuietHoursLabel(bool quiet, int from, int to) => quiet
    ? 'Quiet ${settingsClock(from)} to ${settingsClock(to)}'
    : 'No quiet hours';

/// `Nothing saved yet` when memory is on and empty.
String settingsMemoryLabel({required bool on, required int count}) {
  if (!on) return 'Off';
  if (count == 0) return 'Nothing saved yet';
  return count == 1 ? '1 thing about you' : '$count things about you';
}

/// `just now`, `12 min ago`, `3 hours ago`, `yesterday, 9:00 pm` or
/// `20 December, 9:00 pm`, seen from [now].
String agoLabel(DateTime? then, DateTime now) {
  if (then == null) return '';
  final Duration d = now.difference(then);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) {
    final int m = d.inMinutes;
    return '$m minute${m == 1 ? '' : 's'} ago';
  }
  final DateTime local = then.toLocal();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime day = DateTime(local.year, local.month, local.day);
  final String time = clockText(local.hour * 60 + local.minute);
  if (day == today) {
    final int h = d.inHours;
    return h <= 1 ? '1 hour ago' : '$h hours ago';
  }
  if (day == today.subtract(const Duration(days: 1))) {
    return 'yesterday, $time';
  }
  const List<String> months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${local.day} ${months[local.month - 1]}, $time';
}

/// The Memory page's group names, in the design's order.
const Map<String, String> memoryTopicNames = <String, String>{
  MemoryTopics.routine: 'Routine',
  MemoryTopics.food: 'Food',
  MemoryTopics.money: 'Money',
  MemoryTopics.talk: 'How I talk to you',
};

/// Where a fact came from, as the Memory page shows it under each fact.
String memoryFromText(MemoryFact fact) {
  if (fact.sourceDetail.isNotEmpty) return fact.sourceDetail;
  return fact.source == MemorySources.noticed
      ? 'I noticed, you said yes'
      : 'You told me';
}
