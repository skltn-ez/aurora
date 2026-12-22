part of 'planner.dart';

/// Steps for tasks: adding with repeats, changing by words, and matching.
extension _TaskSteps on Planner {
  List<Step> _addTask(AddTask r, bool fromService, TaskGroup? group) {
    // A service may leave the group's words in the title it gives back.
    final title = group == null
        ? r.title.trim()
        : extractGroup(r.title.trim(), [group]).text;
    if (title.isEmpty) {
      return const [SayStep('What should the task be called?')];
    }
    final clean = sentenceCase(
      title.length > 200 ? title.substring(0, 200) : title,
    );
    final day = dayKey(r.day);
    final time = r.time?.minutesSinceMidnight;
    final lead = r.leadMinutes < 0
        ? 0
        : (r.leadMinutes > maxLeadMinutes ? maxLeadMinutes : r.leadMinutes);
    AddTaskAction one(String at, String repeat) => AddTaskAction(
      title: clean,
      day: at,
      timeMinutes: time,
      leadMinutes: lead,
      repeat: repeat,
      groupId: group?.id,
      groupName: group?.name,
    );
    switch (r.repeat.type) {
      case RepeatType.never:
        return [ActStep(one(day, ''), fromService: fromService)];
      case RepeatType.daily:
        return [ActStep(one(day, 'day'), fromService: fromService)];
      case RepeatType.weekdays:
        return [ActStep(one(day, 'weekday'), fromService: fromService)];
      case RepeatType.weekly:
        // The repository repeats on one weekday per row: one row per day.
        return [
          for (final d in r.repeat.days.toList()..sort())
            ActStep(one(_nextOn(day, d), 'week'), fromService: fromService),
        ];
    }
  }

  /// The first day on or after [from] whose ISO weekday is [isoDay] (1 = Monday).
  String _nextOn(String from, int isoDay) {
    var cursor = from;
    while (weekdayOf(cursor) + 1 != isoDay) {
      cursor = addDays(cursor, 1);
    }
    return cursor;
  }

  List<int> _habitDays(TaskRepeat repeat) => switch (repeat.type) {
    RepeatType.never || RepeatType.daily => [0, 1, 2, 3, 4, 5, 6],
    RepeatType.weekdays => [0, 1, 2, 3, 4],
    RepeatType.weekly => [for (final d in repeat.days.toList()..sort()) d - 1],
  };

  /// Moves a timed task by [shift] minutes. Past midnight the day moves too.
  Step _shift(Task task, int shift, String day, int? lead, bool fromService) {
    final at = task.timeMinutes;
    if (at == null) return SayStep('"${task.title}" has no time to move.');
    final total = at + shift;
    final dayOffset = (total / 1440).floor();
    return ActStep(
      ChangeTaskAction(
        taskId: task.id,
        title: task.title,
        day: addDays(day, dayOffset),
        timeMinutes: total - dayOffset * 1440,
        leadMinutes: lead,
      ),
      fromService: fromService,
    );
  }

  Future<Step> _change(ChangeTask r, bool fromService) async {
    final candidates = await openTasks(db, tasks, _today);
    final m = matchTask(r.words, candidates);
    if (m is! FoundTask) return _noMatch(r.words, m);
    final task = m.open.task;
    if (r.shiftMinutes != null) {
      return _shift(
        task,
        r.shiftMinutes!,
        m.open.day,
        r.leadMinutes,
        fromService,
      );
    }
    final day = r.day == null ? null : dayKey(r.day!);
    final title = r.title?.trim();
    final lead = r.leadMinutes;
    if (day == null &&
        r.time == null &&
        (title == null || title.isEmpty) &&
        lead == null) {
      return SayStep('What should I change about "${task.title}"?');
    }
    final time = r.time == null
        ? null
        : _resolveTime(r, task, day ?? m.open.day);
    return ActStep(
      ChangeTaskAction(
        taskId: task.id,
        title: task.title,
        newTitle: title == null || title.isEmpty ? null : title,
        day: day,
        timeMinutes: time,
        leadMinutes: lead,
      ),
      fromService: fromService,
    );
  }

  /// A time said without am or pm keeps the task's own half of the day, or
  /// for a new time today, the next matching o'clock.
  int _resolveTime(ChangeTask r, Task task, String targetDay) {
    final t = r.time!;
    final exact = t.minutesSinceMidnight;
    if (!r.timeUnclear || t.hour == 0 || t.hour >= 12) return exact;
    final am = exact;
    final pm = exact + 720;
    final own = task.timeMinutes;
    if (own != null) return own >= 720 ? pm : am;
    if (targetDay == _today) {
      return am >= minuteNow(ctx) ? am : pm;
    }
    return am;
  }

  SayStep _noMatch(String words, TaskMatch m) => switch (m) {
    ManyTaskMatch(:final names) => SayStep(
      'Which one do you mean: ${_either(names)}?',
    ),
    NoTaskMatch(:final names) => SayStep(
      names.isEmpty
          ? 'I can\'t find a task called "$words".'
          : 'I can\'t find a task called "$words". Did you mean '
                '${_either(names)}?',
    ),
    _ => SayStep('I can\'t find a task called "$words".'),
  };

  String _either(List<String> names) {
    if (names.length <= 1) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} or '
        '${names.last}';
  }
}
