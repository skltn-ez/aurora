import 'package:aurora/data/time.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(ensureTimeZonesInitialized);

  test('both names for Nepal resolve to +5:45', () {
    const zones = TzZoneResolver();
    final at = DateTime.utc(2026, 12, 22);
    expect(zones.offsetMinutes('Asia/Kathmandu', at), 345);
    expect(zones.offsetMinutes('Asia/Katmandu', at), 345);
  });

  test('a task due sooner than its lead time still rings at its start', () {
    final ctx = AppClock(clock: () => DateTime.utc(2026, 12, 22, 10));
    final plan = planReminders(
      ctx: ctx,
      settings: const ReminderSettings(),
      tasks: const [
        TaskReminderItem(
          id: 'a',
          title: 'Tea',
          day: '2026-12-22',
          timeMinutes: 605,
          leadMinutes: 10,
        ),
      ],
    );
    expect(plan.single.ringAtUtc, DateTime.utc(2026, 12, 22, 10, 5));
  });
}
