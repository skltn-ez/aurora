/// Plain words about a habit's state: the line the AI is given, the reply
/// after a log that goes over a limit, and the answers to questions about one
/// habit. Every number comes from the saved rows, never from a model.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/data/data.dart' hide MealItem;

/// The longest note the AI is given for one habit.
const int aiNoteMax = 100;

/// The longest line the AI is given for one habit.
const int aiHabitLineMax = 260;

/// The most of a habit's name the AI is given.
const int _nameMax = 60;

/// How many steps of a routine were ticked from a saved step list.
int doneStepCount(String? csv) =>
    csv == null || csv.isEmpty ? 0 : csv.split(',').length;

/// One habit's state today as one line, for example
/// `Coffee: at most 2 cups a day, 4 today, 2 over, last logged 14:10. Note:
/// "cut my caffeine to 2 cups a day"`. The line is at most [maxLength] long,
/// and the note is cut before the state is.
String habitStateLine({
  required Habit habit,
  required HabitEntry? entry,
  required int stepCount,
  required bool plannedToday,
  required AppClock ctx,
  int maxLength = aiHabitLineMax,
}) {
  final int value = entry?.value ?? 0;
  final int goal = habit.goal ?? 0;
  final bool limit = HabitRepository.isLimit(habit);
  final String unit = _unitOf(habit);
  final List<String> parts = <String>[];
  if (habit.kind == 'count') {
    parts.add(limit ? 'at most $goal$unit a day' : '$goal$unit a day');
  }
  final String? reminder = _reminderWords(habit);
  if (reminder != null) parts.add(reminder);
  switch (habit.kind) {
    case 'count':
      parts.add('$value today');
    case 'steps':
      parts.add(
        '${doneStepCount(entry?.doneSteps)} of $stepCount steps done today',
      );
    default:
      parts.add(value > 0 ? 'done today' : 'not done today');
  }
  if (limit) {
    parts.add(value > goal ? '${value - goal} over' : 'within the limit');
  }
  if (habit.kind == 'count' && value > 0) {
    final String? at = _loggedClock(entry, ctx);
    if (at != null) parts.add('last logged $at');
  }
  if (!plannedToday) parts.add('not planned today');
  final String body =
      '${_clip(habit.name.trim(), _nameMax)}: ${parts.join(', ')}';
  final String note = _clip(
    habit.note.replaceAll(RegExp(r'\s+'), ' ').trim(),
    aiNoteMax,
  );
  if (note.isEmpty) return _clip(body, maxLength);
  const String lead = '. Note: "';
  final int room = maxLength - body.length - lead.length - 1;
  if (room < 1) return _clip(body, maxLength);
  return '$body$lead${_clip(note, room)}"';
}

/// The reply after a log has put a limit habit at [value] today, or null when
/// the habit is not a limit. Over the limit it says so and quotes the note.
String? habitLimitReply(Habit habit, int value) {
  if (!HabitRepository.isLimit(habit)) return null;
  final int goal = habit.goal ?? 0;
  final String unit = _unitOf(habit);
  if (value > goal) {
    final String note = habit.note.trim();
    final String quoted = note.isEmpty ? '' : ' "$note"';
    return "That's $value$unit today. You wanted at most $goal.$quoted";
  }
  return '$value of at most $goal$unit today.';
}

/// The answer to one question about [habit], from its saved rows.
String habitQuestionAnswer({
  required HabitQuestionKind kind,
  required Habit habit,
  required HabitEntry? entry,
  required int stepCount,
  required AppClock ctx,
  required DateTime nowUtc,
}) {
  final String name = habit.name.trim();
  final int value = entry?.value ?? 0;
  final int goal = habit.goal ?? 0;
  final String unit = _unitOf(habit);
  final bool limit = HabitRepository.isLimit(habit);
  final bool counts = habit.kind == 'count';
  final bool done = value > 0;
  final String? last = _lastLogged(habit, entry, ctx, nowUtc);
  final String since = last == null ? '' : ' $last.';
  if (habit.kind == 'steps') {
    final int doneSteps = doneStepCount(entry?.doneSteps);
    return '$name: $doneSteps of $stepCount steps done today.';
  }
  if (!counts) {
    return switch (kind) {
      HabitQuestionKind.over =>
        '$name is a yes or no habit, so it has no limit.',
      _ => '$name: ${done ? 'done' : 'not done'} today.',
    };
  }
  if (limit) {
    final bool over = value > goal;
    return switch (kind) {
      HabitQuestionKind.over =>
        over
            ? 'Yes. $name is over its limit: $value$unit today, at most '
                  '$goal$unit.$since'
            : 'No. $name is within its limit: $value$unit today, at most '
                  '$goal$unit.$since',
      HabitQuestionKind.going =>
        '$name: $value$unit today, limit at most $goal$unit, '
            '${over ? 'over it' : 'within it'}.$since',
      HabitQuestionKind.howMany =>
        '$name: $value$unit today, limit at most $goal$unit.$since',
    };
  }
  return switch (kind) {
    HabitQuestionKind.over =>
      'There is no limit on $name. Goal $goal$unit, $value so far today.',
    HabitQuestionKind.going => '$name: $value of $goal$unit today.$since',
    HabitQuestionKind.howMany =>
      '$name: $value$unit today, goal $goal$unit.$since',
  };
}

/// "every hour 08:00 to 22:00" or "at 07:00", or null without a reminder.
String? _reminderWords(Habit habit) {
  final int? from = habit.reminderMinutes;
  if (from == null) return null;
  final repeat = cleanHabitRepeat(
    from,
    habit.reminderEveryMinutes,
    habit.reminderUntilMinutes,
  );
  if (repeat == null) return 'at ${_clock24(from)}';
  return '${habitEveryText(repeat.every)} ${_clock24(from)} to '
      '${_clock24(repeat.until)}';
}

/// The local clock time of the last log today, `HH:MM`, or null.
String? _loggedClock(HabitEntry? entry, AppClock ctx) {
  final DateTime? at = _loggedAt(entry);
  if (at == null) return null;
  return _clock24(minuteOfDayInZone(at, ctx.zoneName, ctx.zones));
}

/// "Last logged 3 hours ago" for a habit that reminds several times a day,
/// or null when there is no log or the habit rings once.
String? _lastLogged(
  Habit habit,
  HabitEntry? entry,
  AppClock ctx,
  DateTime nowUtc,
) {
  if (habit.reminderEveryMinutes == null) return null;
  final DateTime? at = _loggedAt(entry);
  if (at == null || (entry?.value ?? 0) <= 0) return null;
  final Duration gap = nowUtc.difference(at);
  if (gap.inMinutes < 1) return 'Last logged just now';
  if (gap.inMinutes < 60) {
    final int m = gap.inMinutes;
    return 'Last logged $m ${m == 1 ? 'minute' : 'minutes'} ago';
  }
  final int h = gap.inHours;
  return 'Last logged $h ${h == 1 ? 'hour' : 'hours'} ago';
}

DateTime? _loggedAt(HabitEntry? entry) {
  if (entry == null) return null;
  return DateTime.tryParse(entry.atUtc)?.toUtc();
}

/// " glasses" or "" for a habit without a unit.
String _unitOf(Habit habit) {
  final String unit = (habit.unit ?? '').trim();
  return unit.isEmpty ? '' : ' $unit';
}

/// `HH:MM` on a 24-hour clock.
String _clock24(int minuteOfDay) {
  final int m = ((minuteOfDay % 1440) + 1440) % 1440;
  return '${_two(m ~/ 60)}:${_two(m % 60)}';
}

String _two(int n) => n.toString().padLeft(2, '0');

String _clip(String text, int max) =>
    text.length > max ? text.substring(0, max) : text;
