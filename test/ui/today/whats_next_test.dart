import 'package:aurora/data/data.dart';
import 'package:aurora/ui/today/agenda_data.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:aurora/ui/today/today_format.dart';
import 'package:flutter_test/flutter_test.dart';

const String _today = '2025-12-22';

AgendaItem _event({
  String key = 'e',
  String title = 'Event',
  String day = _today,
  int? start,
  int? end,
  bool done = false,
  List<String> sources = const <String>[],
  String? account,
}) => AgendaItem(
  key: key,
  title: title,
  day: day,
  isEvent: true,
  startMinutes: start,
  endMinutes: end,
  timeZone: 'UTC',
  sourceAccount: account,
  eventId: key,
  eventIds: [key],
  sourceCalendarIds: sources,
  done: done,
);

AgendaItem _task({
  String key = 't',
  String title = 'Task',
  int start = 600,
  bool done = false,
}) => AgendaItem(
  key: key,
  title: title,
  day: _today,
  isEvent: false,
  startMinutes: start,
  timeZone: 'UTC',
  taskId: key,
  done: done,
);

/// 2025-12-22 09:00 UTC.
final AppClock _clock = AppClock(clock: () => DateTime.utc(2025, 12, 22, 9));

void main() {
  group('What is next drops finished and ended items', () {
    test('an event that has ended is not shown', () {
      final items = upcomingItems(
        [_event(key: 'gone', start: 7 * 60, end: 8 * 60)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(items, isEmpty);
    });

    test('an event that has started but not ended stays', () {
      final items = upcomingItems(
        [_event(key: 'running', start: 8 * 60 + 30, end: 9 * 60 + 30)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(items.map((i) => i.key), ['running']);
    });

    test('an event without an end counts as 30 minutes', () {
      // Started at 8:45, so it is over at 9:15 and still on at 9:00.
      final running = upcomingItems(
        [_event(key: 'a', start: 8 * 60 + 45)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(running, hasLength(1));
      // Started at 8:20, so over at 8:50 and gone at 9:00.
      final over = upcomingItems(
        [_event(key: 'b', start: 8 * 60 + 20)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(over, isEmpty);
    });

    test('a done task is not shown', () {
      final items = upcomingItems(
        [_task(key: 'd', done: true)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(items, isEmpty);
    });

    test('an unfinished task whose time has passed stays', () {
      final items = upcomingItems(
        [_task(key: 'late', start: 8 * 60)],
        clock: _clock,
        zone: 'UTC',
      );
      expect(items.map((i) => i.key), ['late']);
    });

    test('the next item is the first one left, with the same-day then', () {
      final plan = agendaPlan(
        [
          _event(key: 'over', start: 6 * 60, end: 7 * 60),
          _task(key: 'next', start: 10 * 60),
          _event(key: 'then', start: 11 * 60, end: 12 * 60),
        ],
        clock: _clock,
        zone: 'UTC',
      );
      expect(plan.next?.key, 'next');
      expect(plan.then?.key, 'then');
    });

    test('the Today line for an event shows its calendars by name', () {
      final event = _event(
        key: 'x',
        start: 10 * 60,
        end: 11 * 60,
        sources: const ['1', '2'],
      );
      expect(
        whatsNextSub(
          event,
          settings: const <String, Setting>{},
          names: const {'1': 'Study', '2': 'Personal'},
        ),
        '10:00 to 11:00 am, Personal and Study',
      );
    });
  });

  group('calendar names', () {
    const names = <String, String>{
      '1': 'Study',
      '2': 'Personal',
      '3': 'Study',
      '4': 'Work',
      '5': 'Gym',
      '6': 'Kids',
      '7': 'Home',
    };

    test('a numeric id never shows; an unknown id is Calendar', () {
      expect(calendarNameOf('99', const {}), 'Calendar');
      expect(calendarNameOf(null, names), 'Calendar');
      expect(calendarNameOf('', names), 'Calendar');
      expect(calendarNameOf('1', names), 'Study');
    });

    test('one calendar is its name', () {
      expect(calendarNamesText(['1'], names), 'Study');
    });

    test('two calendars join with and, without repeats', () {
      expect(calendarNamesText(['1', '3', '2'], names), 'Personal and Study');
    });

    test('three calendars are all listed', () {
      expect(
        calendarNamesText(['1', '2', '4'], names),
        'Personal, Study and Work',
      );
    });

    test('more than three show two names and a count', () {
      expect(
        calendarNamesText(['1', '2', '3', '4', '5', '6', '7'], names),
        'Gym, Home and 4 more',
      );
    });

    test('unknown ids collapse into one Calendar', () {
      expect(calendarNamesText(['88', '99'], names), 'Calendar');
    });

    test('the order of ids does not change the text', () {
      expect(
        calendarNamesText(['7', '5', '1', '2'], names),
        calendarNamesText(['1', '2', '5', '7'], names),
      );
    });
  });
}
