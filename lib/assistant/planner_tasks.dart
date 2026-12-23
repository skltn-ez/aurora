part of 'planner.dart';

/// Steps for tasks: adding with repeats, changing by words, and matching.
extension _TaskSteps on Planner {
  List<Step> _addTask(
    AddTask r,
    bool fromService,
    TaskGroup? group, {
    String? newGroupName,
  }) {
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
      groupName: group?.name ?? newGroupName,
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

  /// A change to the task the user named, or null when it alters nothing.
  ///
  /// A day, time, title or lead equal to what the task already has is dropped
  /// before the action is built, so a repeating task's own start day never
  /// moves because the same day was named. When every part is dropped there is
  /// nothing to do: from a service the answer text speaks, told about through
  /// [unchanged]; from the built-in parser a plain sentence says so.
  Future<Step?> _change(
    ChangeTask r,
    bool fromService,
    List<String>? unchanged,
  ) async {
    final candidates = await openTasks(db, tasks, _today);
    final m = matchTask(r.words, candidates);
    if (m is! FoundTask) return _noMatch(r.words, m);
    final task = m.open.task;
    if (r.shiftMinutes != null) {
      if (r.shiftMinutes == 0) {
        unchanged?.add(task.title);
        if (fromService) return null;
        return SayStep(alreadySetAnswer(task.title));
      }
      return _shift(
        task,
        r.shiftMinutes!,
        m.open.day,
        r.leadMinutes,
        fromService,
      );
    }
    final saidDay = r.day == null ? null : dayKey(r.day!);
    final title = r.title?.trim();
    final saidGroup = r.group?.trim() ?? '';
    if (saidDay == null &&
        r.time == null &&
        (title == null || title.isEmpty) &&
        r.leadMinutes == null &&
        saidGroup.isEmpty) {
      return SayStep('What should I change about "${task.title}"?');
    }
    if (saidGroup.isNotEmpty && saidGroup.length > kGroupNameMax) {
      return SayStep('A category name can be at most $kGroupNameMax letters.');
    }
    // The group the task already sits in: naming it changes nothing.
    final TaskGroup? group = saidGroup.isEmpty
        ? null
        : await _groupByName(saidGroup);
    final alreadyThere =
        group != null && task.groupId != null && task.groupId == group.id;
    if (saidGroup.isNotEmpty && alreadyThere && _onlyGroup(r)) {
      unchanged?.add(task.title);
      if (fromService) return null;
      return SayStep(alreadySetAnswer(task.title));
    }
    // Only what differs is kept: naming what is already there is no change.
    // A repeat found on a later day keeps its start day when that day is named.
    final day = saidDay == null || saidDay == task.day || saidDay == m.open.day
        ? null
        : saidDay;
    final resolved = r.time == null
        ? null
        : _resolveTime(r, task, saidDay ?? m.open.day);
    final time = resolved == task.timeMinutes ? null : resolved;
    final newTitle = title == null || title.isEmpty || title == task.title
        ? null
        : title;
    final lead = r.leadMinutes == task.reminderLeadMinutes
        ? null
        : r.leadMinutes;
    final moveGroup = saidGroup.isEmpty || alreadyThere ? null : saidGroup;
    if (day == null &&
        time == null &&
        newTitle == null &&
        lead == null &&
        moveGroup == null) {
      unchanged?.add(task.title);
      if (fromService) return null;
      return SayStep(alreadySetAnswer(task.title));
    }
    return ActStep(
      ChangeTaskAction(
        taskId: task.id,
        title: task.title,
        newTitle: newTitle,
        day: day,
        timeMinutes: time,
        leadMinutes: lead,
        groupName: moveGroup,
        createsGroup: moveGroup != null && group == null,
      ),
      fromService: fromService,
    );
  }

  /// True when a group is the only thing the request changes.
  bool _onlyGroup(ChangeTask r) =>
      r.day == null &&
      r.time == null &&
      r.leadMinutes == null &&
      (r.title == null || r.title!.trim().isEmpty) &&
      r.shiftMinutes == null;

  /// The group named [name], as the group sheet matches it.
  Future<TaskGroup?> _groupByName(String name) async {
    final wanted = name.trim().toLowerCase();
    for (final g in await groups.groups()) {
      if (g.name.trim().toLowerCase() == wanted) return g;
    }
    return null;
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
