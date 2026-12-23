/// When a habit reminds on one day: once, or again and again between two
/// times. Every screen, card and alarm reads the times from here, so what is
/// shown is always what will ring.
library;

import 'time.dart';

/// The shortest and longest gap between two reminders of one habit.
const int minHabitEveryMinutes = 15;
const int maxHabitEveryMinutes = 720;

/// The day hours used when nobody said any: 8:00 am to 10:00 pm.
const int defaultHabitFromMinutes = 8 * 60;
const int defaultHabitUntilMinutes = 22 * 60;

/// A usable repeat, or null when the reminder rings only once: no start, no
/// gap, a gap over [maxHabitEveryMinutes], or an end too early for a second
/// reminder. A gap under [minHabitEveryMinutes] becomes that.
({int every, int until})? cleanHabitRepeat(int? from, int? every, int? until) {
  if (from == null || every == null || every <= 0) return null;
  if (every > maxHabitEveryMinutes) return null;
  final int gap = every < minHabitEveryMinutes ? minHabitEveryMinutes : every;
  final int end = (until ?? defaultHabitUntilMinutes).clamp(0, 1439);
  if (from + gap > end) return null;
  return (every: gap, until: end);
}

/// Every minute of the day this habit reminds at, earliest first. Empty when
/// it has no reminder.
List<int> habitReminderTimes(int? from, int? every, int? until) {
  if (from == null) return const <int>[];
  final repeat = cleanHabitRepeat(from, every, until);
  if (repeat == null) return <int>[from];
  return <int>[for (int m = from; m <= repeat.until; m += repeat.every) m];
}

/// "6:00 pm", or "every hour, 8:00 am to 10:00 pm". Null without a reminder.
String? habitReminderText(int? from, int? every, int? until) {
  if (from == null) return null;
  final repeat = cleanHabitRepeat(from, every, until);
  if (repeat == null) return clockText(from);
  return '${habitEveryText(repeat.every)}, '
      '${clockText(from)} to ${clockText(repeat.until)}';
}

/// "every hour", "every 2 hours", "every 45 min" or "every 1 hour 30 min".
String habitEveryText(int minutes) {
  if (minutes == 60) return 'every hour';
  final int hours = minutes ~/ 60;
  final int rest = minutes % 60;
  if (hours == 0) return 'every $rest min';
  final String h = hours == 1 ? '1 hour' : '$hours hours';
  return rest == 0 ? 'every $h' : 'every $h $rest min';
}
