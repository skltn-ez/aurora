import 'package:aurora/data/data.dart';
import 'package:aurora/ui/today/plan_rows.dart';
import 'package:flutter_test/flutter_test.dart';

final AppClock _clock = AppClock(
  clock: () => DateTime.utc(2025, 12, 22, 10, 0),
);
const String _today = '2025-12-22';

Task _task({
  required String id,
  required String title,
  int? timeMinutes,
  bool done = false,
  String day = _today,
}) => Task(
  id: id,
  title: title,
  day: day,
  timeMinutes: timeMinutes,
  timeZone: timeMinutes == null ? null : 'UTC',
  reminderLeadMinutes: 0,
  repeat: '',
  done: done,
  source: 'user',
  createdAtUtc: '2025-01-01T00:00:00.000Z',
  updatedAtUtc: '2025-01-01T00:00:00.000Z',
);

TaskOccurrence _occ(Task task, {bool? done}) => TaskOccurrence(
  task: task,
  day: task.day,
  done: done ?? task.done,
  repeats: false,
);

void main() {
  test('taskIsLate is false at exact minute and true after', () {
    final TaskOccurrence exact = _occ(
      _task(id: 'a', title: 'A', timeMinutes: 10 * 60),
    );
    final TaskOccurrence past = _occ(
      _task(id: 'b', title: 'B', timeMinutes: 9 * 60 + 59),
    );
    expect(
      taskIsLate(exact, clock: _clock, zone: 'UTC', today: _today),
      isFalse,
    );
    expect(taskIsLate(past, clock: _clock, zone: 'UTC', today: _today), isTrue);
  });

  List<PlanRow> rows({
    List<TaskOccurrence> tasks = const <TaskOccurrence>[],
    List<AgendaItem> events = const <AgendaItem>[],
    List<Bill> bills = const <Bill>[],
  }) => planRows(
    tasks: tasks,
    events: events,
    habits: const [],
    bills: bills,
    clock: _clock,
    zone: 'UTC',
    calendarNames: const <String, String>{'work': 'Work'},
    currency: 'Rs',
  );

  AgendaItem event(int start, int end, {String day = _today}) => AgendaItem(
    key: 'e$start',
    title: 'Meeting',
    day: day,
    isEvent: true,
    startMinutes: start,
    endMinutes: end,
    timeZone: 'UTC',
    eventId: 'e$start',
    sourceCalendarIds: const <String>['work'],
  );

  test('late leads its day, any time comes last, done is over', () {
    final List<PlanRow> out = rows(
      tasks: <TaskOccurrence>[
        _occ(_task(id: 'any', title: 'Any')),
        _occ(_task(id: 'soon', title: 'Soon', timeMinutes: 11 * 60)),
        _occ(_task(id: 'done', title: 'Done', timeMinutes: 8 * 60, done: true)),
        _occ(_task(id: 'late', title: 'Late', timeMinutes: 9 * 60)),
      ],
    );
    expect(out.map((PlanRow r) => r.title), <String>[
      'Late',
      'Done',
      'Soon',
      'Any',
    ]);
    expect(out.map((PlanRow r) => r.late), <bool>[true, false, false, false]);
    expect(out.map((PlanRow r) => r.over), <bool>[false, true, false, false]);
    expect(out.last.when, 'Any time');
  });

  test('event text at the exact start and end minute', () {
    String sub(int start, int end) =>
        rows(events: <AgendaItem>[event(start, end)]).single.sub;
    expect(sub(9 * 60, 10 * 60), 'Ended 10:00 am, Work');
    expect(sub(10 * 60, 11 * 60), 'Now, until 11:00 am, Work');
    expect(sub(10 * 60 + 1, 11 * 60), 'Until 11:00 am, Work');
  });

  test('an event that ended on an earlier day is left out', () {
    expect(
      rows(events: <AgendaItem>[event(540, 600, day: '2025-12-21')]),
      isEmpty,
    );
  });

  test('a list over several days stays in day order', () {
    TaskOccurrence at(String day, int? minutes) => _occ(
      _task(
        id: '$day $minutes',
        title: '$day $minutes',
        day: day,
        timeMinutes: minutes,
      ),
    );
    final List<TaskOccurrence> out = lateFirst(
      <TaskOccurrence>[
        at('2025-12-24', 60),
        at('2025-12-23', 1200),
        at(_today, 660),
        at(_today, 540),
        at('2025-12-20', null),
      ],
      clock: _clock,
      zone: 'UTC',
      today: _today,
    );
    expect(out.map((TaskOccurrence o) => o.task.title), <String>[
      '2025-12-20 null',
      '$_today 540',
      '$_today 660',
      '2025-12-23 1200',
      '2025-12-24 60',
    ]);
  });
}
