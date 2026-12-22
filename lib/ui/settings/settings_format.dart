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
