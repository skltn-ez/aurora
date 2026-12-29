/// The rows of "What's next": tasks, bills, habits and events in one list,
/// each knowing what kind it is. Also the "Late" rule Today shares.
library;

import 'package:aurora/data/data.dart';

import '../habits/habit_view.dart';
import 'calendar_names.dart';
import 'today_format.dart';

enum PlanKind { task, bill, habit, event }

/// Sorts a row without a time after every row that has one.
const int _anyTime = 1441;

class PlanRow {
  const PlanRow._({
    required this.kind,
    required this.title,
    required this.day,
    required this.minutes,
    required this.sub,
    this.over = false,
    this.late = false,
    this.task,
    this.event,
    this.habit,
    this.groupColor,
  });

  final PlanKind kind;
  final String title;
  final String day;

  /// Minute of the day, null for "Any time".
  final int? minutes;

  /// The line under the title, empty when there is nothing to say.
  final String sub;

  /// Done, or ended for an event. Today's rows that are over fold away.
  final bool over;

  /// Today, with a time that has passed, and not done.
  final bool late;

  /// Set for a task and for a bill.
  final TaskOccurrence? task;
  final AgendaItem? event;
  final HabitVm? habit;

  /// The task group's colour, or null when it has no group.
  final int? groupColor;

  bool get repeats => task?.repeats ?? false;
  String get when => minutes == null ? 'Any time' : clockText(minutes!);
}

/// True when a task of today has a time that has passed and is not done.
bool taskIsLate(
  TaskOccurrence o, {
  required AppClock clock,
  required String zone,
  required String today,
}) {
  final int? start = o.timeMinutes;
  if (o.done || o.day != today || start == null) return false;
  return start <
      minuteOfDayInZone(clock.now().toUtc(), o.timeZone ?? zone, clock.zones);
}

/// The bill that task [taskId] pays, paid ones included.
Bill? billForTask(List<Bill> bills, String taskId) =>
    bills.where((Bill b) => b.taskId == taskId).firstOrNull;

/// "Bill, Rs 1,200", or "Bill, paid" once it is.
String billSub(Bill bill, {required bool done, required String currency}) =>
    done
    ? 'Bill, paid'
    : 'Bill, ${moneyText(bill.amountMinor, currency: currency)}';

/// Tasks from earlier days first, then late ones, then by day and time.
/// Equal rows keep their order.
List<TaskOccurrence> lateFirst(
  List<TaskOccurrence> items, {
  required AppClock clock,
  required String zone,
  required String today,
}) {
  int rank(TaskOccurrence o) => o.day.compareTo(today) < 0
      ? 0
      : taskIsLate(o, clock: clock, zone: zone, today: today)
      ? 1
      : 2;
  final List<(int, TaskOccurrence)> indexed = items.indexed.toList()
    ..sort(((int, TaskOccurrence) a, (int, TaskOccurrence) b) {
      final int byRank = rank(a.$2).compareTo(rank(b.$2));
      if (byRank != 0) return byRank;
      final int byDay = a.$2.day.compareTo(b.$2.day);
      if (byDay != 0) return byDay;
      final int byTime = (a.$2.timeMinutes ?? _anyTime).compareTo(
        b.$2.timeMinutes ?? _anyTime,
      );
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  return <TaskOccurrence>[for (final (_, TaskOccurrence o) in indexed) o];
}

/// Every row of "What's next", by day, late ones first, then by time.
List<PlanRow> planRows({
  required List<TaskOccurrence> tasks,
  required List<AgendaItem> events,
  required List<HabitVm> habits,
  required List<Bill> bills,
  required AppClock clock,
  required String zone,
  required Map<String, String> calendarNames,
  required String currency,
  Map<String, TaskGroup> groups = const <String, TaskGroup>{},
}) {
  final String today = clock.today();
  final List<PlanRow> out = <PlanRow>[
    for (final TaskOccurrence o in tasks)
      if (o.timeMinutes != null || o.day == today)
        _taskRow(
          o,
          billForTask(bills, o.task.id),
          clock,
          zone,
          currency,
          groups[o.task.groupId],
        ),
    for (final AgendaItem e in events)
      if (!e.allDay && e.startMinutes != null)
        ?_eventRow(e, clock, zone, calendarNames),
    for (final HabitVm h in habits)
      if (h.plannedToday && h.habit.reminderMinutes != null)
        PlanRow._(
          kind: PlanKind.habit,
          title: h.name,
          day: today,
          minutes: _habitReminderMinute(h, clock, zone),
          sub: h.isCheck
              ? (h.full ? 'Habit, done' : 'Habit')
              : 'Habit, ${h.valueText}',
          over: h.full,
          habit: h,
        ),
  ];
  return out..sort((PlanRow a, PlanRow b) {
    final int byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    if (a.late != b.late) return a.late ? -1 : 1;
    final int byTime = (a.minutes ?? _anyTime).compareTo(b.minutes ?? _anyTime);
    if (byTime != 0) return byTime;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
}

/// The next reminder still to come today, or the last one once all passed.
int _habitReminderMinute(HabitVm h, AppClock clock, String zone) {
  final Habit habit = h.habit;
  final List<int> times = habitReminderTimes(
    habit.reminderMinutes,
    habit.reminderEveryMinutes,
    habit.reminderUntilMinutes,
  );
  final int now = minuteOfDayInZone(
    clock.now().toUtc(),
    habit.timeZone ?? zone,
    clock.zones,
  );
  for (final int minute in times) {
    if (minute >= now) return minute;
  }
  return times.last;
}

PlanRow _taskRow(
  TaskOccurrence o,
  Bill? bill,
  AppClock clock,
  String zone,
  String currency,
  TaskGroup? group,
) {
  final String billText = bill == null
      ? ''
      : billSub(bill, done: o.done, currency: currency);
  final String sub = <String>[
    ?group?.name,
    if (billText.isNotEmpty) billText,
  ].join(', ');
  return PlanRow._(
    kind: bill == null ? PlanKind.task : PlanKind.bill,
    title: o.task.title,
    day: o.day,
    minutes: o.timeMinutes,
    sub: sub,
    over: o.done,
    late: taskIsLate(o, clock: clock, zone: zone, today: clock.today()),
    task: o,
    groupColor: group?.color,
  );
}

/// Null for an event of an earlier day that has ended.
PlanRow? _eventRow(
  AgendaItem e,
  AppClock clock,
  String zone,
  Map<String, String> names,
) {
  final String today = clock.today();
  final bool over = eventIsOver(
    eventSpanOfItem(e),
    now: clock.now(),
    zones: clock.zones,
    defaultZone: zone,
  );
  if (over && e.day.compareTo(today) < 0) return null;
  final String end = clockText(e.endMinutes ?? e.startMinutes!);
  final bool started =
      e.day == today &&
      !resolveLocal(
        e.timeZone ?? zone,
        e.day,
        e.startMinutes!,
        clock.zones,
      ).isAfter(clock.now().toUtc());
  final String state = over
      ? 'Ended $end'
      : started
      ? 'Now, until $end'
      : 'Until $end';
  final String from = calendarNamesText(
    e.sourceCalendarIds.isNotEmpty
        ? e.sourceCalendarIds
        : <String>[e.sourceAccount ?? ''],
    names,
  );
  return PlanRow._(
    kind: PlanKind.event,
    title: e.title,
    day: e.day,
    minutes: e.startMinutes,
    sub: <String>[state, ?shortPlace(e.location), from].join(', '),
    over: over,
    event: e,
  );
}
