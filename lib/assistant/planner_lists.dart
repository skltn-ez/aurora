part of 'planner.dart';

/// List answers built from the app's own repositories, never from the model's
/// words.
extension _ListPlanner on Planner {
  Future<List<Step>> _listItems(ListItems r) async {
    if (r.kind == ListKind.spending) {
      return _spendingList(r.day, r.lastDay);
    }
    final String today = ctx.today();
    final bool early =
        ctx.now().hour < 4 &&
        r.day == addDays(today, 1) &&
        (r.kind == ListKind.day ||
            r.kind == ListKind.tasks ||
            r.kind == ListKind.events);
    if (early) {
      return <Step>[
        ...await _oneList(r.kind, today),
        ...await _oneList(r.kind, r.day),
      ];
    }
    return _oneList(r.kind, r.day);
  }

  Future<List<Step>> _questionDayList(int offset) async {
    final String today = ctx.today();
    final String day = offset == 0 ? today : addDays(today, 1);
    final bool early = offset == 1 && ctx.now().hour < 4;
    if (early) {
      return <Step>[
        ...await _oneList(ListKind.day, today),
        ...await _oneList(ListKind.day, day),
      ];
    }
    return _oneList(ListKind.day, day);
  }

  Future<List<Step>> _oneList(ListKind kind, String day) => switch (kind) {
    ListKind.tasks => _tasksList(day),
    ListKind.events => _eventsList(day),
    ListKind.day => _dayList(day),
    ListKind.habits => _habitsList(day),
    ListKind.meals => _mealsList(day),
    ListKind.spending => _spendingList(day, day),
  };

  Future<List<Step>> _tasksList(String day) async {
    final List<TaskOccurrence> all = await tasks.occurrencesBetween(day, day);
    if (all.isEmpty) return <Step>[SayStep(_nothingPlanned(day))];
    all.sort(_taskOrder);
    final int open = all.where((TaskOccurrence o) => !o.done).length;
    final List<TalkListRow> rows = <TalkListRow>[
      for (final TaskOccurrence o in all.take(maxTalkListRows))
        TalkListRow(
          type: TalkListRowType.task,
          id: o.task.id,
          title: o.task.title,
          minutes: o.task.timeMinutes,
          right: o.task.timeMinutes == null
              ? 'No time'
              : clockText(o.task.timeMinutes!),
          done: o.done,
        ),
    ];
    final String body = _taskSentence(day, all.take(maxTalkListRows).toList());
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading: '${_titleDay(day)}, $open ${open == 1 ? 'task' : 'tasks'}',
          kind: TalkListKind.tasks,
          day: day,
          rows: rows,
        ),
      ),
    ];
  }

  Future<List<Step>> _eventsList(String day) async {
    final List<AgendaItem> events = calendar.mergedItemsOf(
      await calendar.watchRange(day, day).first,
    )..sort(_eventOrder);
    if (events.isEmpty) return <Step>[SayStep(_nothingPlanned(day))];
    final List<TalkListRow> rows = <TalkListRow>[
      for (final AgendaItem e in events.take(maxTalkListRows))
        TalkListRow(
          type: TalkListRowType.event,
          id: e.eventId ?? e.key,
          title: e.title,
          minutes: e.allDay ? null : e.startMinutes,
          right: e.allDay || e.startMinutes == null
              ? 'All day'
              : clockText(e.startMinutes!),
        ),
    ];
    final String body =
        '${_onDay(day)} you have ${events.length} '
        '${events.length == 1 ? 'event' : 'events'}: '
        '${_joinWords(events.take(maxTalkListRows).map(_eventText).toList())}.';
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading:
              '${_titleDay(day)}, ${events.length} '
              '${events.length == 1 ? 'event' : 'events'}',
          kind: TalkListKind.events,
          day: day,
          rows: rows,
        ),
      ),
    ];
  }

  Future<List<Step>> _dayList(String day) async {
    final List<TaskOccurrence> occ = await tasks.occurrencesBetween(day, day)
      ..sort(_taskOrder);
    final List<AgendaItem> events = calendar.mergedItemsOf(
      await calendar.watchRange(day, day).first,
    )..sort(_eventOrder);
    if (occ.isEmpty && events.isEmpty) {
      return <Step>[SayStep(_nothingPlanned(day))];
    }
    final int openTasks = occ.where((TaskOccurrence o) => !o.done).length;
    final List<TalkListRow> rows = <TalkListRow>[
      for (final TaskOccurrence o in occ.take(maxTalkListRows))
        TalkListRow(
          type: TalkListRowType.task,
          id: o.task.id,
          title: o.task.title,
          minutes: o.task.timeMinutes,
          right: o.task.timeMinutes == null
              ? 'No time'
              : clockText(o.task.timeMinutes!),
          done: o.done,
        ),
      for (final AgendaItem e in events.take(maxTalkListRows))
        TalkListRow(
          type: TalkListRowType.event,
          id: e.eventId ?? e.key,
          title: e.title,
          minutes: e.allDay ? null : e.startMinutes,
          right: e.allDay || e.startMinutes == null
              ? 'All day'
              : clockText(e.startMinutes!),
        ),
    ]..sort(_rowOrder);
    final List<String> counts = <String>[
      if (openTasks > 0 || events.isEmpty)
        '$openTasks ${openTasks == 1 ? 'task' : 'tasks'}',
      if (events.isNotEmpty)
        '${events.length} ${events.length == 1 ? 'event' : 'events'}',
    ];
    final String body = openTasks == 0 && events.isEmpty
        ? '${_onDay(day)} everything is done: '
              '${_joinWords(_orderedTexts(occ, events))}.'
        : '${_onDay(day)} you have ${counts.join(' and ')}: '
              '${_joinWords(_orderedTexts(occ.where((TaskOccurrence o) => !o.done).toList(), events))}.';
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading: '${_titleDay(day)}, ${counts.join(' and ')}',
          kind: TalkListKind.day,
          day: day,
          rows: rows.take(maxTalkListRows).toList(),
        ),
      ),
    ];
  }

  Future<List<Step>> _habitsList(String day) async {
    final List<Habit> due = await habits.watchDueOn(day).first;
    if (due.isEmpty) {
      return <Step>[SayStep(_nothingHabits(day))];
    }
    final List<TalkListRow> rows = <TalkListRow>[];
    final List<String> texts = <String>[];
    for (final Habit habit in due.take(maxTalkListRows)) {
      final HabitEntry? entry = await habits.entryOn(habit.id, day);
      final int value = entry?.value ?? 0;
      String? right;
      var done = false;
      switch (habit.kind) {
        case 'count':
          right = '$value of ${habit.goal ?? 0}';
          done = HabitRepository.isDone(habit, 0, entry);
        case 'steps':
          final int steps = (await habits.watchSteps(habit.id).first).length;
          final String csv = entry?.doneSteps ?? '';
          final int doneSteps = csv.isEmpty ? 0 : csv.split(',').length;
          right = '$doneSteps of $steps';
          done = HabitRepository.isDone(habit, steps, entry);
        default:
          done = value > 0;
      }
      rows.add(
        TalkListRow(
          type: TalkListRowType.habit,
          id: habit.id,
          title: habit.name,
          right: right,
          done: done,
        ),
      );
      texts.add(right == null ? habit.name : '${habit.name} ($right)');
    }
    final String body =
        '${_onDay(day)} you have ${due.length} '
        '${due.length == 1 ? 'habit' : 'habits'}: ${_joinWords(texts)}.';
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading:
              '${_titleDay(day)}, ${due.length} '
              '${due.length == 1 ? 'habit' : 'habits'}',
          kind: TalkListKind.habits,
          day: day,
          rows: rows,
        ),
      ),
    ];
  }

  Future<List<Step>> _mealsList(String day) async {
    final List<MealBundle> meals = await food.watchMealsOn(day).first;
    if (meals.isEmpty) {
      return <Step>[SayStep('Nothing was eaten ${_shortDay(day)}.')];
    }
    int kcalOf(MealBundle bundle) => bundle.items.fold<int>(
      0,
      (int sum, item) => sum + (item.kcal * item.servings).round(),
    );
    final int total = meals.fold<int>(
      0,
      (int sum, MealBundle bundle) => sum + kcalOf(bundle),
    );
    final List<TalkListRow> rows = <TalkListRow>[];
    final List<String> texts = <String>[];
    for (final MealBundle bundle in meals.take(maxTalkListRows)) {
      final int kcal = kcalOf(bundle);
      final String title = bundle.items.isNotEmpty
          ? bundle.items.map((item) => item.name).join(', ')
          : (bundle.meal.note.isNotEmpty
                ? bundle.meal.note
                : (bundle.meal.mealType.isNotEmpty
                      ? bundle.meal.mealType
                      : 'Meal'));
      rows.add(
        TalkListRow(
          type: TalkListRowType.meal,
          id: bundle.meal.id,
          title: title,
          right: '${_groupedInt(kcal)} kcal',
        ),
      );
      texts.add('$title (${_groupedInt(kcal)} kcal)');
    }
    final String body =
        '${_onDay(day)} you ate ${meals.length} '
        '${meals.length == 1 ? 'meal' : 'meals'}: ${_joinWords(texts)}. '
        'Total ${_groupedInt(total)} kcal.';
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading: 'Eaten ${_shortDay(day)}, ${_groupedInt(total)} kcal',
          kind: TalkListKind.meals,
          day: day,
          rows: rows,
        ),
      ),
    ];
  }

  Future<List<Step>> _spendingList(String from, String to) async {
    final List<MoneyTransaction> all = await money
        .watchTransactionsBetween(from, to)
        .first;
    final List<MoneyTransaction> spent =
        all.where((MoneyTransaction t) => t.kind == 'expense').toList()
          ..sort((MoneyTransaction a, MoneyTransaction b) {
            final int byDay = b.day.compareTo(a.day);
            if (byDay != 0) return byDay;
            return b.amountMinor.compareTo(a.amountMinor);
          });
    if (spent.isEmpty) {
      return <Step>[SayStep('Nothing was spent ${_periodWord(from, to)}.')];
    }
    final Map<String, String> categories = <String, String>{
      for (final Category c in await money.categories()) c.id: c.name,
    };
    // The total covers every expense, also those past the last row shown.
    final int total = spent.fold<int>(
      0,
      (int sum, MoneyTransaction t) => sum + t.amountMinor,
    );
    final List<TalkListRow> rows = <TalkListRow>[];
    final List<String> texts = <String>[];
    for (final MoneyTransaction tx in spent.take(maxTalkListRows)) {
      final String title = tx.note.trim().isNotEmpty
          ? tx.note.trim()
          : (categories[tx.categoryId] ?? 'Spending');
      final String amount = await money.cash(tx.amountMinor);
      rows.add(
        TalkListRow(
          type: TalkListRowType.expense,
          id: tx.id,
          title: title,
          right: amount,
        ),
      );
      texts.add('$title $amount');
    }
    final String cash = await money.cash(total);
    final String period = _periodWord(from, to);
    final String body =
        '${_sentenceStart(period)} you spent $cash: ${_joinWords(texts)}.';
    return <Step>[
      ListStep(
        text: body,
        list: TalkList(
          heading: 'Spent $period, $cash',
          kind: TalkListKind.spending,
          day: from,
          rows: rows,
        ),
      ),
    ];
  }

  int _taskOrder(TaskOccurrence a, TaskOccurrence b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    final int? at = a.task.timeMinutes;
    final int? bt = b.task.timeMinutes;
    if (at == null && bt == null) {
      return _compareTitles(a.task.title, b.task.title);
    }
    if (at == null) return 1;
    if (bt == null) return -1;
    final int byTime = at.compareTo(bt);
    return byTime != 0 ? byTime : _compareTitles(a.task.title, b.task.title);
  }

  int _eventOrder(AgendaItem a, AgendaItem b) {
    final int? at = a.allDay ? null : a.startMinutes;
    final int? bt = b.allDay ? null : b.startMinutes;
    if (at == null && bt == null) return _compareTitles(a.title, b.title);
    if (at == null) return 1;
    if (bt == null) return -1;
    final int byTime = at.compareTo(bt);
    return byTime != 0 ? byTime : _compareTitles(a.title, b.title);
  }

  int _rowOrder(TalkListRow a, TalkListRow b) {
    if (a.type != b.type) {
      if (a.type == TalkListRowType.task && a.done) return 1;
      if (b.type == TalkListRowType.task && b.done) return -1;
    }
    if (a.type == TalkListRowType.task &&
        b.type == TalkListRowType.task &&
        a.done != b.done) {
      return a.done ? 1 : -1;
    }
    final int? at = a.minutes;
    final int? bt = b.minutes;
    if (at == null && bt == null) return _compareTitles(a.title, b.title);
    if (at == null) return 1;
    if (bt == null) return -1;
    final int byTime = at.compareTo(bt);
    return byTime != 0 ? byTime : _compareTitles(a.title, b.title);
  }

  int _compareTitles(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());

  String _taskText(TaskOccurrence o) => o.task.timeMinutes == null
      ? o.task.title
      : '${o.task.title} at ${clockText(o.task.timeMinutes!)}';

  String _eventText(AgendaItem e) => e.allDay || e.startMinutes == null
      ? e.title
      : '${e.title} at ${clockText(e.startMinutes!)}';

  String _taskSentence(String day, List<TaskOccurrence> occ) {
    final int open = occ.where((TaskOccurrence o) => !o.done).length;
    final String noun = occ.length == 1 ? 'task' : 'tasks';
    return '${_onDay(day)} you have ${occ.length} $noun'
        '${open < occ.length ? ', $open still open' : ''}: '
        '${_joinWords(occ.map(_taskText).toList())}.';
  }

  List<String> _orderedTexts(
    List<TaskOccurrence> occ,
    List<AgendaItem> events,
  ) {
    final List<({int? minutes, String title, String text})> items =
        <({int? minutes, String title, String text})>[
          for (final TaskOccurrence o in occ.take(maxTalkListRows))
            (
              minutes: o.task.timeMinutes,
              title: o.task.title,
              text: _taskText(o),
            ),
          for (final AgendaItem e in events.take(maxTalkListRows))
            (
              minutes: e.allDay ? null : e.startMinutes,
              title: e.title,
              text: _eventText(e),
            ),
        ]..sort((a, b) {
          if (a.minutes == null && b.minutes == null) {
            return _compareTitles(a.title, b.title);
          }
          if (a.minutes == null) return 1;
          if (b.minutes == null) return -1;
          final int byTime = a.minutes!.compareTo(b.minutes!);
          return byTime != 0 ? byTime : _compareTitles(a.title, b.title);
        });
    return items.map((e) => e.text).toList();
  }

  String _joinWords(List<String> parts) {
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.single;
    return '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
  }

  String _titleDay(String day) {
    final String today = ctx.today();
    if (day == today) return 'Today';
    if (day == addDays(today, 1)) return 'Tomorrow';
    if (day == addDays(today, -1)) return 'Yesterday';
    return '${weekdayName(day)}, ${_dayOfMonth(day)}';
  }

  String _shortDay(String day) {
    final String today = ctx.today();
    if (day == today) return 'today';
    if (day == addDays(today, 1)) return 'tomorrow';
    if (day == addDays(today, -1)) return 'yesterday';
    return 'on ${_titleDay(day)}';
  }

  String _onDay(String day) {
    final String today = ctx.today();
    if (day == today) return 'Today';
    if (day == addDays(today, 1)) return 'Tomorrow';
    if (day == addDays(today, -1)) return 'Yesterday';
    return 'On ${_titleDay(day)}';
  }

  String _dayOfMonth(String day) {
    final p = parseDay(day);
    return '${p.day} ${_monthName(p.month)}';
  }

  String _monthName(int month) {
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
    return months[month - 1];
  }

  String _nothingPlanned(String day) {
    final String today = ctx.today();
    final p = parseDay(day);
    final String heading =
        '${weekdayName(day)} ${p.day} ${_monthName(p.month)}';
    if (day == today) {
      return 'Nothing is planned for today, $heading.';
    }
    if (day == addDays(today, 1)) {
      return 'Nothing is planned for tomorrow, $heading.';
    }
    if (day == addDays(today, -1)) {
      return 'Nothing is planned for yesterday, $heading.';
    }
    return 'Nothing is planned for ${weekdayName(day)}, ${p.day} '
        '${_monthName(p.month)}.';
  }

  String _nothingHabits(String day) {
    return 'No habits are planned ${_shortDay(day)}.';
  }

  String _periodWord(String from, String to) {
    if (from == to) return _shortDay(from);
    final String today = ctx.today();
    final DateTime t = DateTime.parse(today);
    final String monday = addDays(today, DateTime.monday - t.weekday);
    final String sunday = addDays(monday, 6);
    final int lastDay = DateTime(t.year, t.month + 1, 0).day;
    final String monthStart = '${today.substring(0, 7)}-01';
    final String monthEnd =
        '${today.substring(0, 7)}-${lastDay.toString().padLeft(2, '0')}';
    if (from == monday && to == sunday) return 'this week';
    if (from == monthStart && to == monthEnd) return 'this month';
    return 'from ${_titleDay(from)} to ${_titleDay(to)}';
  }

  String _sentenceStart(String period) {
    if (period == 'this week') return 'This week';
    if (period == 'this month') return 'This month';
    if (period.startsWith('from ')) {
      return 'From ${period.substring(5)}';
    }
    if (period == 'today') return 'Today';
    if (period == 'tomorrow') return 'Tomorrow';
    if (period == 'yesterday') return 'Yesterday';
    return 'On ${period.substring(3)}';
  }

  String _groupedInt(int value) => value.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match _) => ',',
  );
}
