import 'package:aurora/data/time.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(ensureTimeZonesInitialized);

  AppClock clockAt(DateTime utc, {String zone = 'UTC'}) =>
      AppClock(clock: () => utc, zones: const TzZoneResolver(), zoneName: zone);

  const settings = ReminderSettings();

  TaskReminderItem task(
    String id,
    String day, {
    int? time,
    String? zone,
    int lead = 0,
    bool done = false,
  }) => TaskReminderItem(
    id: id,
    title: 'Task $id',
    day: day,
    timeMinutes: time,
    timeZone: zone,
    leadMinutes: lead,
    done: done,
  );

  group('time zones', () {
    test('Asia/Kathmandu +5:45 lands on the right UTC instant', () {
      // Now: 2025-12-22 00:00 UTC. A 9:00 task tomorrow in Kathmandu
      // (+345 min, no DST) rings at 03:15 UTC.
      final ctx = clockAt(DateTime.utc(2025, 12, 22));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [task('a', '2025-12-23', time: 540, zone: 'Asia/Kathmandu')],
      );
      expect(plan, hasLength(1));
      expect(plan.single.ringAtUtc, DateTime.utc(2025, 12, 23, 3, 15));
      expect(plan.single.zone, 'Asia/Kathmandu');
    });

    test('daylight saving: 9:00 stays 9:00 local across spring forward', () {
      final ctx = clockAt(DateTime.utc(2025, 3, 1));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [
          task('before', '2025-03-08', time: 540, zone: 'America/New_York'),
          task('after', '2025-03-09', time: 540, zone: 'America/New_York'),
          task('later', '2025-03-10', time: 540, zone: 'America/New_York'),
        ],
      );
      final byKey = {for (final p in plan) p.key: p.ringAtUtc};
      // EST (-300) before Mar 9 07:00Z, EDT (-240) after.
      expect(byKey['task:before:2025-03-08'], DateTime.utc(2025, 3, 8, 14));
      expect(byKey['task:after:2025-03-09'], DateTime.utc(2025, 3, 9, 13));
      expect(byKey['task:later:2025-03-10'], DateTime.utc(2025, 3, 10, 13));
    });

    test('an unknown zone uses the device offset, never a silent UTC', () {
      final at = DateTime.utc(2026, 1, 15);
      // With a known device zone the fallback is that zone's offset.
      expect(
        const TzZoneResolver(deviceZone: 'America/New_York')
            .offsetMinutes('Not/AZone', at),
        -300,
      );
      // Without one it is the OS local offset at that instant.
      expect(
        const TzZoneResolver().offsetMinutes('Not/AZone', at),
        at.toLocal().timeZoneOffset.inMinutes,
      );
    });

    test('daylight saving: 9:00 stays 9:00 local across fall back', () {
      // Now Oct 20 so Nov 1 and Nov 3 are both inside the 14-day window.
      final ctx = clockAt(DateTime.utc(2025, 10, 20));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [
          task('before', '2025-11-01', time: 540, zone: 'America/New_York'),
          task('after', '2025-11-03', time: 540, zone: 'America/New_York'),
        ],
      );
      final byKey = {for (final p in plan) p.key: p.ringAtUtc};
      expect(byKey['task:before:2025-11-01'], DateTime.utc(2025, 11, 1, 13));
      expect(byKey['task:after:2025-11-03'], DateTime.utc(2025, 11, 3, 14));
    });
  });

  group('quiet hours', () {
    // Default quiet hours 22:00 -> 07:00 crossing midnight.
    const quiet = ReminderSettings(
      quietEnabled: true,
      quietFromMinutes: 1320,
      quietToMinutes: 420,
      defaultReminderMinutes: 1380, // 23:00 nudge
    );

    test('an automatic nudge inside quiet hours is held to 07:00 next day', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: quiet,
        tasks: [task('u', '2025-12-23')],
      );
      expect(plan, hasLength(1));
      final p = plan.single;
      expect(p.automatic, isTrue);
      // 23:00 on the 23rd is quiet; released to 07:00 on the 24th.
      expect(p.ringAtUtc, DateTime.utc(2025, 12, 24, 7));
      expect(p.day, '2025-12-23'); // occurrence day kept for Done
    });

    test('a morning nudge inside quiet hours releases the same day', () {
      const morning = ReminderSettings(
        quietEnabled: true,
        quietFromMinutes: 1320,
        quietToMinutes: 420,
        defaultReminderMinutes: 400, // 06:40
      );
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: morning,
        tasks: [task('u', '2025-12-23')],
      );
      expect(plan.single.ringAtUtc, DateTime.utc(2025, 12, 23, 7));
    });

    test('an exact picked time still rings inside quiet hours', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: quiet,
        tasks: [task('t', '2025-12-23', time: 1410)], // 23:30 picked
      );
      expect(plan.single.ringAtUtc, DateTime.utc(2025, 12, 23, 23, 30));
      expect(plan.single.automatic, isFalse);
    });

    test('quiet hours off: the nudge rings at the default time', () {
      const off = ReminderSettings(
        quietEnabled: false,
        defaultReminderMinutes: 1380,
      );
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: off,
        tasks: [task('u', '2025-12-23')],
      );
      expect(plan.single.ringAtUtc, DateTime.utc(2025, 12, 23, 23));
    });
  });

  group('leads, repeats and skipping', () {
    test('lead time rings before the picked time', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [task('t', '2025-12-23', time: 600, lead: 30)],
      );
      expect(plan.single.ringAtUtc, DateTime.utc(2025, 12, 23, 9, 30));
    });

    test('a start sooner than its lead still rings, at the start', () {
      // Now 10:00; a 10:05 task with a 10-minute lead would ring at 09:55 —
      // in the past — so it rings at 10:05 instead of never.
      final ctx = clockAt(DateTime.utc(2026, 12, 22, 10));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        events: const [
          EventReminderItem(
            id: 'e',
            title: 'Call',
            day: '2026-12-22',
            startMinutes: 605,
            leadMinutes: 10,
          ),
        ],
      );
      expect(plan.single.ringAtUtc, DateTime.utc(2026, 12, 22, 10, 5));
    });

    test('a start already past is still skipped', () {
      final ctx = clockAt(DateTime.utc(2026, 12, 22, 10));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [task('t', '2026-12-22', time: 590, lead: 10)],
      );
      expect(plan, isEmpty);
    });

    test('done occurrences and past ones are skipped', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12)); // noon UTC
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [
          task('done', '2025-12-23', time: 600, done: true),
          task('past', '2025-12-22', time: 600), // 10:00, already past
          task('future', '2025-12-23', time: 600),
          task('edge', '2025-12-22', time: 720), // noon == now, not after
        ],
      );
      expect(plan.map((p) => p.refId), ['future']);
    });

    test('repeating task: every occurrence day gets its own reminder', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [
          for (final d in ['2025-12-22', '2025-12-23', '2025-12-24'])
            task('r', d, time: 600),
        ],
      );
      // The 22nd at 10:00 is past (now is noon); 23rd and 24th remain.
      expect(plan.map((p) => p.day), ['2025-12-23', '2025-12-24']);
      expect(plan.map((p) => p.key), [
        'task:r:2025-12-23',
        'task:r:2025-12-24',
      ]);
    });

    test('events need a positive lead; habits skip done days', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        events: [
          EventReminderItem(
            id: 'e1',
            title: 'No lead',
            day: '2025-12-23',
            startMinutes: 600,
            leadMinutes: 0,
          ),
          EventReminderItem(
            id: 'e2',
            title: 'Meeting',
            day: '2025-12-23',
            startMinutes: 600,
            leadMinutes: 15,
          ),
        ],
        habits: [
          HabitReminderItem(
            id: 'h1',
            name: 'Water',
            day: '2025-12-23',
            reminderMinutes: 660,
          ),
          HabitReminderItem(
            id: 'h1',
            name: 'Water',
            day: '2025-12-24',
            reminderMinutes: 660,
            done: true,
          ),
        ],
      );
      expect(plan.map((p) => p.key), [
        'event:e2:2025-12-23',
        'habit:h1:2025-12-23',
      ]);
      // Event rings 15 min before 10:00; habit at 11:00.
      expect(plan[0].ringAtUtc, DateTime.utc(2025, 12, 23, 9, 45));
      expect(plan[1].ringAtUtc, DateTime.utc(2025, 12, 23, 11));
    });
  });

  group('cap and ordering', () {
    test('plan is soonest first and capped at 200', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      // 15 days of hourly nudges would exceed the cap; use distinct minutes
      // across the window instead: 14 days x 20 items = 280 candidates.
      final tasks = <TaskReminderItem>[
        for (var d = 0; d < 14; d++)
          for (var m = 0; m < 20; m++)
            task('t$d-$m', addDays('2025-12-22', d), time: 60 + m),
      ];
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(defaultReminderMinutes: 0),
        tasks: tasks,
      );
      expect(plan, hasLength(reminderPlanCap));
      for (var i = 1; i < plan.length; i++) {
        expect(
          plan[i].ringAtUtc.isBefore(plan[i - 1].ringAtUtc),
          isFalse,
          reason: 'plan must be sorted soonest first',
        );
      }
      // The earliest kept item is the soonest candidate that is still ahead:
      // everything on the 22nd is already past at noon, so it is the 23rd at
      // 01:00 (m = 0 -> minute 60).
      expect(plan.first.ringAtUtc, DateTime.utc(2025, 12, 23, 1));
    });

    test('items outside the 14-day window are ignored', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12));
      final plan = planReminders(
        ctx: ctx,
        settings: settings,
        tasks: [
          task('in', '2025-12-23', time: 600),
          task('out', '2026-01-15', time: 600),
        ],
      );
      expect(plan.map((p) => p.refId), ['in']);
    });
  });
}
