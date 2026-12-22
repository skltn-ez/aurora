import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/src/event_groups.dart';
import 'package:aurora/platform/reminders/src/planner.dart';
import 'package:flutter_test/flutter_test.dart';

final AppClock _ctx = AppClock(clock: () => DateTime.utc(2025, 12, 22, 9));

CalendarEvent _row(
  String id, {
  String source = '1',
  String title = 'Study group',
  String day = '2025-12-23',
  int start = 600,
  int end = 660,
  int lead = 15,
}) => CalendarEvent(
  id: id,
  title: title,
  day: day,
  startMinutes: start,
  endMinutes: end,
  allDay: false,
  timeZone: 'UTC',
  source: source,
  externalId: 'x-$id',
  reminderLeadMinutes: lead,
  createdAtUtc: '2025-01-01T00:00:00.000Z',
  updatedAtUtc: '2025-01-01T00:00:00.000Z',
);

void main() {
  const from = '2025-12-22';
  const to = '2025-12-31';

  List<EventReminderItem> items(List<CalendarEvent> rows) =>
      eventReminderItems(rows, ctx: _ctx, fromDay: from, toDay: to);

  group('eventReminderItems', () {
    test('seven copies become one item, with the longest lead', () {
      final rows = [
        for (var i = 1; i <= 7; i++)
          _row('r$i', source: '$i', lead: i == 4 ? 30 : 10),
      ];
      final out = items(rows);
      expect(out, hasLength(1));
      expect(out.single.id, 'r1');
      expect(out.single.leadMinutes, 30);
    });

    test('copies with no lead anywhere give no reminder', () {
      final out = items([_row('a', lead: 0), _row('b', source: '2', lead: 0)]);
      expect(out, isEmpty);
    });

    test('a copy with no lead does not cancel another copy\'s reminder', () {
      final out = items([_row('a', lead: 0), _row('b', source: '2', lead: 20)]);
      expect(out, hasLength(1));
      expect(out.single.leadMinutes, 20);
    });

    test('two different events at the same time stay two', () {
      final out = items([
        _row('a', title: 'Study group'),
        _row('b', title: 'Dentist'),
      ]);
      expect(out, hasLength(2));
    });

    test('the result does not depend on the row order', () {
      final rows = [
        _row('c', source: '3', lead: 5),
        _row('a', lead: 15),
        _row('b', source: '2', lead: 0),
      ];
      final forward = items(rows);
      final backward = items(rows.reversed.toList());
      expect(backward.map((e) => e.id), forward.map((e) => e.id));
      expect(backward.single.leadMinutes, forward.single.leadMinutes);
    });

    test('events outside the window or without a time are skipped', () {
      final out = items([
        _row('late', day: '2026-02-01'),
        CalendarEvent(
          id: 'allday',
          title: 'Holiday',
          day: '2025-12-23',
          startMinutes: null,
          endMinutes: null,
          allDay: true,
          timeZone: null,
          source: '1',
          externalId: 'x-allday',
          reminderLeadMinutes: 60,
          createdAtUtc: '2025-01-01T00:00:00.000Z',
          updatedAtUtc: '2025-01-01T00:00:00.000Z',
        ),
      ]);
      expect(out, isEmpty);
    });
  });

  group('planned reminders', () {
    PlannedReminder? planFor(List<CalendarEvent> rows) {
      final plan = planReminders(
        ctx: _ctx,
        settings: const ReminderSettings(),
        events: items(rows),
      );
      return plan.isEmpty ? null : plan.single;
    }

    test('seven copies give one planned reminder, keyed by the lowest id', () {
      final plan = planReminders(
        ctx: _ctx,
        settings: const ReminderSettings(),
        events: items([for (var i = 1; i <= 7; i++) _row('r$i', source: '$i')]),
      );
      expect(plan, hasLength(1));
      expect(plan.single.key, 'event:r1:2025-12-23');
    });

    test('a single row keeps the key it always had', () {
      final reminder = planFor([_row('solo')]);
      expect(reminder?.key, 'event:solo:2025-12-23');
    });

    test('the ring time uses the longest lead', () {
      // Starts 10:00 UTC on the 23rd; a 30 minute lead rings at 09:30.
      final reminder = planFor([
        _row('a', lead: 10),
        _row('b', source: '2', lead: 30),
      ]);
      expect(reminder?.ringAtUtc, DateTime.utc(2025, 12, 23, 9, 30));
    });
  });
}
