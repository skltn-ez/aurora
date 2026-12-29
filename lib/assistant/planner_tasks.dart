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
        repeat: task.repeat,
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
    if (m is! FoundTask) {
      if (m is NoTaskMatch) {
        final guess = await soundTask(db, r.words, candidates);
        if (guess != null) {
          return AskCorrectionStep(original: r, title: guess.task.title);
        }
      }
      return _noMatch(r.words, m);
    }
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
        shownTime: time ?? task.timeMinutes,
        repeat: task.repeat,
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

  /// A habit the user asked to log. When no habit matches but exactly one
  /// open task does, that task is marked done instead.
  Future<Step> _logHabit(LogHabit r, bool fromService) async {
    final candidates = await openTasks(db, tasks, _today);
    final exact = await exactHabit(db, r.habit);
    if (exact != null) {
      return _tickHabit(exact, fromService, amount: r.amount.round());
    }
    final exactTask = exactOpenTask(r.habit, candidates);
    if (exactTask != null) return _completeTask(exactTask, fromService);
    final loose = await findHabit(db, r.habit);
    if (loose != null) {
      return _tickHabit(loose, fromService, amount: r.amount.round());
    }
    final m = matchTask(r.habit, candidates);
    if (m is FoundTask) return _completeTask(m.open, fromService);
    return SayStep(
      'There is no habit called "${r.habit}" yet. '
      'Add it first, such as "every day ...". '
      'If it is something you ate, say "I had ...".',
    );
  }

  /// A task the user asked to finish. When no open task matches but a habit
  /// does, that habit is logged instead. A yes-or-no habit already ticked
  /// today is said so and nothing is saved.
  Future<Step> _complete(CompleteTask r, bool fromService) async {
    if (r.refersBack) return const SayStep(whichOneAnswer);
    final candidates = await openTasks(db, tasks, _today);
    final exactTask = exactOpenTask(r.words, candidates);
    final exactHabitRow = await exactHabit(db, r.words);
    if (exactTask != null) return _completeTask(exactTask, fromService);
    if (exactHabitRow != null) {
      return _tickHabit(
        exactHabitRow,
        fromService,
        amount: 1,
        checkTicked: true,
      );
    }
    final m = matchTask(r.words, candidates);
    if (m is FoundTask) return _completeTask(m.open, fromService);
    if (m is ManyTaskMatch) return _noMatch(r.words, m);
    final habit = await findHabit(db, r.words);
    if (habit != null) {
      return _tickHabit(habit, fromService, amount: 1, checkTicked: true);
    }
    final guessTask = await soundTask(db, r.words, candidates);
    final guessHabit = await soundHabit(db, r.words);
    if (guessTask != null && guessHabit == null) {
      return AskCorrectionStep(original: r, title: guessTask.task.title);
    }
    if (guessHabit != null && guessTask == null) {
      return AskCorrectionStep(original: r, title: guessHabit.name);
    }
    return _noMatch(r.words, m);
  }

  Step _completeTask(OpenTask open, bool fromService) => ActStep(
    CompleteTaskAction(
      taskId: open.task.id,
      title: open.task.title,
      day: open.day,
    ),
    fromService: fromService,
  );

  /// One habit tick. A routine (steps) habit is ticked on the Habits page,
  /// never here, and a yes-or-no habit already done today saves nothing when
  /// [checkTicked] is set.
  Future<Step> _tickHabit(
    Habit habit,
    bool fromService, {
    required int amount,
    bool checkTicked = false,
  }) async {
    if (habit.kind == 'steps') {
      return SayStep(
        '"${habit.name}" is a routine. Its steps are ticked off on the '
        'Habits page.',
      );
    }
    if (checkTicked && habit.kind == 'check') {
      final entry =
          await (db.select(db.habitEntries)..where(
                (e) => e.habitId.equals(habit.id) & e.day.equals(_today),
              ))
              .getSingleOrNull();
      if (entry != null && entry.value > 0) {
        return SayStep('"${habit.name}" is already ticked for today.');
      }
    }
    return ActStep(
      LogHabitAction(habitId: habit.id, name: habit.name, amount: amount),
      fromService: fromService,
    );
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
