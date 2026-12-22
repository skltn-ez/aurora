import 'package:aurora/data/data.dart';
import 'package:aurora/ui/today/agenda_data.dart';
import 'package:aurora/ui/today/plan_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

/// Monday 2025-12-22, 09:00 UTC.
final AppClock _clock = AppClock(clock: () => DateTime.utc(2025, 12, 22, 9));
const String _today = '2025-12-22';

Task _task({
  String id = 't1',
  String title = 'Task',
  String day = _today,
  int? timeMinutes,
  String repeat = '',
  bool done = false,
}) => Task(
  id: id,
  title: title,
  day: day,
  timeMinutes: timeMinutes,
  timeZone: timeMinutes == null ? null : 'UTC',
  reminderLeadMinutes: 0,
  repeat: repeat,
  done: done,
  source: 'user',
  createdAtUtc: '2025-01-01T00:00:00.000Z',
  updatedAtUtc: '2025-01-01T00:00:00.000Z',
);

TaskOccurrence _occ(Task task, {String? day, bool? done, bool? repeats}) =>
    TaskOccurrence(
      task: task,
      day: day ?? task.day,
      done: done ?? task.done,
      repeats: repeats ?? task.repeat.isNotEmpty,
    );

AgendaItem _event({
  String key = 'e1',
  String title = 'Event',
  String day = _today,
  int? startMinutes,
  int? endMinutes,
  bool allDay = false,
  String? sourceAccount = 'google',
  bool done = false,
}) => AgendaItem(
  key: key,
  title: title,
  day: day,
  isEvent: true,
  startMinutes: startMinutes,
  endMinutes: endMinutes,
  allDay: allDay,
  timeZone: startMinutes == null ? null : 'UTC',
  sourceAccount: sourceAccount,
  eventId: key,
  done: done,
);

void main() {
  group('mergeAgendaItems', () {
    test('sorts timed tasks and events by day then start time', () {
      final List<AgendaItem> merged = mergeAgendaItems(
        <TaskOccurrence>[
          _occ(_task(id: 'late', title: 'Late', timeMinutes: 20 * 60)),
          _occ(_task(id: 'untimed', title: 'Untimed')),
          _occ(
            _task(
              id: 'tomorrow',
              title: 'Tomorrow',
              day: '2025-12-23',
              timeMinutes: 8 * 60,
            ),
          ),
          _occ(_task(id: 'early', title: 'Early', timeMinutes: 8 * 60)),
        ],
        <AgendaItem>[
          _event(key: 'ev', title: 'Meeting', startMinutes: 9 * 60),
          _event(key: 'allday', title: 'Holiday', allDay: true),
        ],
      );

      expect(merged.map((a) => a.title).toList(), <String>[
        'Early',
        'Meeting',
        'Late',
        'Tomorrow',
      ]);
      expect(merged.where((a) => a.taskId != null).length, 3);
      expect(merged.first.taskId, 'early');
      expect(merged[1].eventId, 'ev');
    });
  });

  group('agendaPlan', () {
    test('an unfinished task whose time passed stays; done ones do not', () {
      final List<AgendaItem> plan = mergeAgendaItems(<TaskOccurrence>[
        _occ(_task(id: 'past', title: 'Past', timeMinutes: 8 * 60)),
        _occ(
          _task(id: 'done', title: 'Done', timeMinutes: 10 * 60),
          done: true,
        ),
        _occ(_task(id: 'next', title: 'Next', timeMinutes: 10 * 60)),
        _occ(_task(id: 'then', title: 'Then', timeMinutes: 11 * 60)),
        _occ(
          _task(
            id: 'later',
            title: 'Later',
            day: '2025-12-23',
            timeMinutes: 9 * 60,
          ),
        ),
      ], const <AgendaItem>[]);

      final ({AgendaItem? next, AgendaItem? then}) nx = agendaPlan(
        plan,
        clock: _clock,
        zone: 'UTC',
      );
      // 'Past' is unfinished, so it stays first; 'Done' is left out.
      expect(nx.next?.title, 'Past');
      expect(nx.then?.title, 'Next');
    });

    test('then stays null when the second item is another day', () {
      final List<AgendaItem> plan = mergeAgendaItems(<TaskOccurrence>[
        _occ(_task(id: 'next', title: 'Next', timeMinutes: 10 * 60)),
        _occ(
          _task(
            id: 'later',
            title: 'Later',
            day: '2025-12-23',
            timeMinutes: 9 * 60,
          ),
        ),
      ], const <AgendaItem>[]);
      final ({AgendaItem? next, AgendaItem? then}) nx = agendaPlan(
        plan,
        clock: _clock,
        zone: 'UTC',
      );
      expect(nx.next?.title, 'Next');
      expect(nx.then, isNull);
    });

    test('is empty when every timed item is done or an event has ended', () {
      final List<AgendaItem> plan = mergeAgendaItems(
        <TaskOccurrence>[
          _occ(
            _task(id: 'done', title: 'Done', timeMinutes: 10 * 60),
            done: true,
          ),
        ],
        <AgendaItem>[
          _event(key: 'ended', startMinutes: 8 * 60, endMinutes: 8 * 60 + 30),
        ],
      );
      final ({AgendaItem? next, AgendaItem? then}) nx = agendaPlan(
        plan,
        clock: _clock,
        zone: 'UTC',
      );
      expect(nx.next, isNull);
      expect(nx.then, isNull);
    });

    test('a running event stays; an event with no end counts 30 minutes', () {
      final List<AgendaItem> plan = mergeAgendaItems(
        <TaskOccurrence>[],
        <AgendaItem>[
          // Started at 8:30, still running at 9:00 (09:00 UTC is the clock).
          _event(
            key: 'running',
            startMinutes: 8 * 60 + 30,
            endMinutes: 9 * 60 + 15,
          ),
          // No end: 30 minutes from 8:00, so over at 8:30.
          _event(key: 'open', startMinutes: 8 * 60),
        ],
      );
      final ({AgendaItem? next, AgendaItem? then}) nx = agendaPlan(
        plan,
        clock: _clock,
        zone: 'UTC',
      );
      expect(nx.next?.eventId, 'running');
      expect(nx.then, isNull);
    });
  });

  group('agendaItemIsPast', () {
    test('true only for today items whose start already passed', () {
      final AgendaItem past = _event(startMinutes: 8 * 60);
      final AgendaItem future = _event(key: 'f', startMinutes: 10 * 60);
      final AgendaItem tomorrow = _event(
        key: 't',
        day: '2025-12-23',
        startMinutes: 8 * 60,
      );
      expect(agendaItemIsPast(past, clock: _clock, zone: 'UTC'), isTrue);
      expect(agendaItemIsPast(future, clock: _clock, zone: 'UTC'), isFalse);
      expect(agendaItemIsPast(tomorrow, clock: _clock, zone: 'UTC'), isFalse);
    });
  });

  group('day labels', () {
    test('dayLabel covers today, tomorrow, weekday and dates', () {
      expect(dayLabel(_today, today: _today), 'Today');
      expect(dayLabel('2025-12-23', today: _today), 'Tomorrow');
      expect(dayLabel('2025-12-24', today: _today), 'Wednesday');
      expect(dayLabel('2025-12-29', today: _today), '29 December');
    });

    test('dayHeading adds the weekday for far dates', () {
      expect(dayHeading(_today, today: _today), 'Today');
      expect(dayHeading('2025-12-29', today: _today), 'Monday 29 December');
    });

    test('longDayLabel matches the header style', () {
      expect(longDayLabel(_today), 'Monday 22 December');
    });

    test('dayChoices lists the next week and keeps an outside day', () {
      final List<String> choices = dayChoices('2025-11-01', today: _today);
      expect(choices.first, '2025-11-01');
      expect(choices.length, 8);
      expect(choices.last, addDays(_today, 6));
      expect(dayChoiceLabel(_today, today: _today), 'Today');
      expect(dayChoiceLabel('2025-12-24', today: _today), 'Wednesday');
    });
  });

  group('eventSpan and sourceLabel', () {
    test('formats same-meridiem spans compactly', () {
      expect(
        eventSpan(_event(startMinutes: 10 * 60, endMinutes: 10 * 60 + 45)),
        '10:00 to 10:45 am',
      );
      expect(
        eventSpan(_event(startMinutes: 13 * 60, endMinutes: 14 * 60 + 30)),
        '1:00 to 2:30 pm',
      );
      expect(
        eventSpan(_event(startMinutes: 11 * 60 + 30, endMinutes: 13 * 60)),
        '11:30 am to 1:00 pm',
      );
      expect(eventSpan(_event(startMinutes: 10 * 60)), '10:00 am');
      expect(
        eventSpan(_event(startMinutes: 10 * 60, endMinutes: 9 * 60)),
        '10:00 am',
      );
    });

    test('sourceLabel names known calendars', () {
      expect(sourceLabel('google'), 'Google Calendar');
      expect(sourceLabel('outlook'), 'Outlook');
      expect(sourceLabel('device'), 'Phone calendar');
      expect(sourceLabel(null), 'Calendar');
      expect(sourceLabel('ical'), 'Ical');
    });
  });

  group('decodePayload and planRowsOf', () {
    test('decodes objects and rejects bad input', () {
      expect(decodePayload(null), isNull);
      expect(decodePayload(''), isNull);
      expect(decodePayload('not json'), isNull);
      expect(decodePayload('[1,2]'), isNull);
      expect(decodePayload('{"a":1}')?['a'], 1);
    });

    test('planRowsOf parses rows and skips malformed entries', () {
      final List<PlanRow> rows = planRowsOf(<String, Object?>{
        'rows': <Object?>[
          <String, Object?>{'title': 'Gym', 'timeMinutes': 360},
          <String, Object?>{'title': '  '},
          'junk',
          <String, Object?>{'title': 'Walk', 'repeat': 'day'},
        ],
      });
      expect(rows.length, 2);
      expect(rows[0].title, 'Gym');
      expect(rows[0].timeMinutes, 360);
      expect(rows[1].repeat, 'day');
      expect(planRowsOf(null), isEmpty);
      expect(planRowsOf(<String, Object?>{'rows': 'x'}), isEmpty);
    });
  });

  group('suggestionEnabled', () {
    Map<String, Setting> settings(Map<String, String> off) => <String, Setting>{
      for (final MapEntry<String, String> e in off.entries)
        e.key: Setting(key: e.key, type: 'bool', value: 'false'),
    };

    Suggestion suggestion(String kind) => Suggestion(
      id: 's1',
      kind: kind,
      title: 'T',
      body: '',
      state: 'open',
      day: null,
      payload: null,
      createdAtUtc: '2025-01-01T00:00:00.000Z',
      decidedAtUtc: null,
    );

    test('routes kinds to their settings toggles', () {
      const Map<String, String> empty = <String, String>{};
      expect(suggestionEnabled(suggestion('food'), settings(empty)), isTrue);
      expect(
        suggestionEnabled(
          suggestion('food'),
          settings(<String, String>{SettingKeys.suggestionsFood: 'x'}),
        ),
        isFalse,
      );
      expect(
        suggestionEnabled(
          suggestion('task'),
          settings(<String, String>{SettingKeys.suggestionsSchedule: 'x'}),
        ),
        isFalse,
      );
      expect(
        suggestionEnabled(
          suggestion('money'),
          settings(<String, String>{SettingKeys.suggestionsMoney: 'x'}),
        ),
        isFalse,
      );
      expect(
        suggestionEnabled(
          suggestion('habit'),
          settings(<String, String>{SettingKeys.suggestionsInsights: 'x'}),
        ),
        isFalse,
      );
      expect(suggestionEnabled(suggestion('unknown'), settings(empty)), isTrue);
    });
  });

  group('todayAndComingUp', () {
    test('overdue one-offs lead Today and count toward left', () {
      final split = todayAndComingUp(
        <TaskOccurrence>[_occ(_task(id: 't', title: 'Today'))],
        <TaskOccurrence>[
          _occ(_task(id: 'r', title: 'Rent', day: '2025-12-20')),
        ],
        today: _today,
      );
      expect(split.today.map((o) => o.task.title), <String>['Rent', 'Today']);
      expect(split.left, 2);
      expect(split.later, isEmpty);
    });

    test('done and later-day open tasks stay out of Today', () {
      final split = todayAndComingUp(const <TaskOccurrence>[], <TaskOccurrence>[
        _occ(_task(id: 'd', title: 'Done', day: '2025-12-20'), done: true),
        _occ(_task(id: 'f', title: 'Future', day: '2025-12-25')),
      ], today: _today);
      expect(split.today, isEmpty);
      expect(split.left, 0);
    });

    test('a repeat on Today is not repeated in Coming up', () {
      Task t() => _task(id: 'd', title: 'Daily', repeat: 'day');
      final split = todayAndComingUp(
        <TaskOccurrence>[
          _occ(t()),
          _occ(t(), day: '2025-12-23'),
          _occ(t(), day: '2025-12-24'),
        ],
        const <TaskOccurrence>[],
        today: _today,
      );
      expect(split.today.single.task.title, 'Daily');
      expect(split.later, isEmpty);
    });

    test('a repeat off Today shows once, on its next day', () {
      Task w() =>
          _task(id: 'w', title: 'Weekly', day: '2025-12-24', repeat: 'week');
      final split = todayAndComingUp(
        <TaskOccurrence>[
          _occ(w(), day: '2025-12-24'),
          _occ(_task(id: 'o', title: 'One off', day: '2025-12-25')),
          _occ(w(), day: '2025-12-31'),
        ],
        const <TaskOccurrence>[],
        today: _today,
      );
      expect(split.later.map((o) => '${o.task.title}@${o.day}'), <String>[
        'Weekly@2025-12-24',
        'One off@2025-12-25',
      ]);
      expect(split.left, 0);
    });
  });

  group('agendaFrom', () {
    test('labels tasks and events', () {
      final AgendaItem task = mergeAgendaItems(<TaskOccurrence>[
        _occ(_task(id: 't', timeMinutes: 600)),
      ], const <AgendaItem>[]).single;
      expect(agendaFrom(task, settings: const <String, Setting>{}), 'Task');
      final Map<String, Setting> both = <String, Setting>{
        SettingKeys.calendarSyncWay: const Setting(
          key: SettingKeys.calendarSyncWay,
          type: 'string',
          value: 'both',
        ),
        SettingKeys.calendarHome: const Setting(
          key: SettingKeys.calendarHome,
          type: 'string',
          value: 'google',
        ),
      };
      expect(
        agendaFrom(
          task,
          settings: both,
          names: const <String, String>{'google': 'Google Calendar'},
          writesOn: true,
        ),
        'Task, also in Google Calendar',
      );
      // Writing off: a task never says "also in", whatever the settings say.
      expect(
        agendaFrom(
          task,
          settings: both,
          names: const <String, String>{'google': 'Google Calendar'},
        ),
        'Task',
      );
      expect(
        agendaFrom(
          _event(sourceAccount: 'phone'),
          settings: const <String, Setting>{},
          names: const <String, String>{'phone': 'Phone calendar'},
        ),
        'Phone calendar',
      );
    });

    test('a task names an unknown home as Calendar, never the raw id', () {
      final AgendaItem task = mergeAgendaItems(<TaskOccurrence>[
        _occ(_task(id: 't', timeMinutes: 600)),
      ], const <AgendaItem>[]).single;
      final String text = agendaFrom(
        task,
        settings: <String, Setting>{
          SettingKeys.calendarSyncWay: const Setting(
            key: SettingKeys.calendarSyncWay,
            type: 'string',
            value: 'both',
          ),
          SettingKeys.calendarHome: const Setting(
            key: SettingKeys.calendarHome,
            type: 'string',
            value: '12',
          ),
        },
        writesOn: true,
      );
      expect(text, 'Task, also in Calendar');
    });
  });
}
