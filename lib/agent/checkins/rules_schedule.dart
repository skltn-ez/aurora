/// Schedule rules: tasks that keep slipping, habits done at another time,
/// a crowded tomorrow, and mornings that suit the user.
library;

import '../../data/data.dart';
import 'checkin_action.dart';
import 'checkin_facts.dart';

/// Minimum events at one hour before a slipping task is suggested.
const int slipMinEvents = 2;

/// A timed task moved or missed at the same hour (last 30 days).
List<SuggestionCandidate> slippingTaskRule(CheckInFacts f) {
  final events = <int, List<String>>{}; // hour -> task ids
  // Moves: an update row whose before and after differ in day or time.
  for (final change in f.taskChanges) {
    final before = decodeChangeState(change.beforeState);
    final after = decodeChangeState(change.afterState);
    for (final target in before.keys) {
      if (!target.startsWith('task:')) continue;
      final b = _data(before[target]);
      final a = _data(after[target]);
      if (b == null || a == null) continue;
      final fromTime = b['timeMinutes'] as int?;
      if (fromTime == null) continue;
      if (b['day'] == a['day'] && fromTime == a['timeMinutes']) continue;
      events.putIfAbsent(fromTime ~/ 60, () => []).add(b['id']! as String);
    }
  }
  // Misses: one-off timed tasks from before today that are still not done.
  final from = addDays(f.today, -checkInWindowDays);
  for (final t in f.tasks) {
    if (t.repeat.isNotEmpty || t.done || t.timeMinutes == null) continue;
    if (t.day.compareTo(from) < 0 || t.day.compareTo(f.today) >= 0) continue;
    events.putIfAbsent(t.timeMinutes! ~/ 60, () => []).add(t.id);
  }

  final out = <SuggestionCandidate>[];
  final hours = events.keys.toList()..sort();
  for (final hour in hours) {
    final count = events[hour]!.length;
    if (count < slipMinEvents) continue;
    // The next open timed task at that hour is the one to move.
    final open =
        f.tasks
            .where(
              (t) =>
                  t.repeat.isEmpty &&
                  !t.done &&
                  t.timeMinutes != null &&
                  t.timeMinutes! ~/ 60 == hour &&
                  t.day.compareTo(f.today) >= 0,
            )
            .toList()
          ..sort((a, b) => a.day.compareTo(b.day));
    if (open.isEmpty) continue;
    final task = open.first;
    final to = (hour * 60 + 120).clamp(0, 1380);
    out.add(
      SuggestionCandidate(
        key: 'slip:${task.id}',
        group: 'schedule',
        kind: 'task',
        title: 'Move a task that keeps slipping',
        sentence:
            'You moved or missed $count tasks at ${clockText(hour * 60)} '
            'in the last $checkInWindowDays days.',
        lockText: 'A task keeps slipping. Plan it for later?',
        rank: 10,
        day: task.day,
        action: MoveTasks([
          TaskMove(
            taskId: task.id,
            title: task.title,
            fromDay: task.day,
            fromTime: task.timeMinutes,
            toDay: task.day,
            toTime: to,
          ),
        ]),
      ),
    );
  }
  return out;
}

Map<String, Object?>? _data(Object? snapshot) {
  if (snapshot is! Map) return null;
  final data = snapshot['data'];
  return data is Map ? data.cast<String, Object?>() : null;
}

/// A habit planned on 3 days in a row and missed each time, when the user
/// usually does it at another time (from at least 3 completions).
List<SuggestionCandidate> habitTimeRule(CheckInFacts f) {
  final out = <SuggestionCandidate>[];
  final createdAfter = addDays(f.today, -14);
  for (final h in f.habits) {
    final created = f.dayOf(DateTime.parse(h.createdAtUtc));
    if (created.compareTo(createdAfter) > 0) continue;
    final weekdays = h.weekdays.split(',').map(int.parse).toSet();
    final steps = f.habitSteps[h.id] ?? 0;
    final entries = {
      for (final e in f.habitEntries)
        if (e.habitId == h.id) e.day: e,
    };
    bool done(String day) => HabitRepository.isDone(h, steps, entries[day]);

    var missed = 0;
    var day = addDays(f.today, -1);
    for (var i = 0; i < 14 && missed < 3; i++, day = addDays(day, -1)) {
      if (!weekdays.contains(weekdayOf(day))) continue;
      if (done(day)) break; // a planned day that was done ends the streak
      missed++;
    }
    if (missed < 3) continue;

    final times = [
      for (final e in entries.values)
        if (HabitRepository.isDone(h, steps, e))
          f.minuteOf(DateTime.parse(e.atUtc)),
    ]..sort();
    if (times.length < 3) continue;
    final to = (times[times.length ~/ 2] ~/ 5) * 5;
    // A habit that reminds all day has no single time to move.
    if (h.reminderEveryMinutes != null) continue;
    final current = h.reminderMinutes;
    if (current != null && (to - current).abs() < 30) continue;

    out.add(
      SuggestionCandidate(
        key: 'habit-time:${h.id}',
        group: 'schedule',
        kind: 'habit',
        title: 'Move ${h.name} to a time you keep',
        sentence:
            'You missed ${h.name} on $missed planned days in a row. '
            'You usually do it around ${clockText(to)}.',
        lockText: 'A habit could fit a better time.',
        rank: 20,
        action: SetHabitReminder(habitId: h.id, from: current, to: to),
      ),
    );
  }
  return out;
}

/// More than six timed things tomorrow (timed tasks plus timed events).
List<SuggestionCandidate> crowdedTomorrowRule(CheckInFacts f) {
  final n = f.tomorrowTimedCount;
  if (n <= 6) return const [];
  final tomorrow = addDays(f.today, 1);
  return [
    SuggestionCandidate(
      key: 'crowded:$tomorrow',
      group: 'schedule',
      kind: 'task',
      title: 'Tomorrow looks crowded',
      sentence: 'Tomorrow has $n timed things.',
      lockText: 'Tomorrow looks busy. Take a look?',
      rank: 40,
      day: tomorrow,
      action: OpenDay(tomorrow),
    ),
  ];
}

/// Plan mornings: most timed tasks finished in the last 14 days were before
/// noon, and three open tasks next week have no time yet.
List<SuggestionCandidate> planMorningsRule(CheckInFacts f) {
  final from = addDays(f.today, -14);
  final byId = {for (final t in f.tasks) t.id: t};
  var finished = 0;
  var morning = 0;
  void count(Task t, String day) {
    if (t.timeMinutes == null || day.compareTo(from) < 0) return;
    if (day.compareTo(f.today) >= 0) return;
    finished++;
    if (t.timeMinutes! < 720) morning++;
  }

  for (final t in f.tasks) {
    if (t.repeat.isEmpty && t.done) count(t, t.day);
  }
  for (final c in f.completions) {
    final t = byId[c.taskId];
    if (t != null && c.done) count(t, c.day);
  }
  if (finished < 10 || morning * 100 < finished * 60) return const [];

  final tomorrow = addDays(f.today, 1);
  final last = addDays(f.today, 7);
  final open =
      f.tasks
          .where(
            (t) =>
                t.repeat.isEmpty &&
                !t.done &&
                t.timeMinutes == null &&
                t.day.compareTo(tomorrow) >= 0 &&
                t.day.compareTo(last) <= 0,
          )
          .toList()
        ..sort((a, b) {
          final c = a.day.compareTo(b.day);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
  if (open.length < 3) return const [];
  final picks = open.take(3).toList();
  final ids = picks.map((t) => t.id).toList()..sort();
  return [
    SuggestionCandidate(
      key: 'mornings:${ids.join('+')}',
      group: 'insights',
      kind: 'task',
      title: 'Do the hard tasks before noon',
      sentence:
          '$morning of the $finished timed tasks you finished in the last '
          '14 days were before noon. Plan three open tasks for 9:00 am?',
      rank: 30,
      action: PlanMornings([
        for (final t in picks)
          TaskMove(
            taskId: t.id,
            title: t.title,
            fromDay: t.day,
            fromTime: null,
            toDay: t.day,
            toTime: 540,
          ),
      ]),
    ),
  ];
}
