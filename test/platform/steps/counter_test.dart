import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/platform/steps/steps.dart';

void main() {
  const day = '2025-12-22';
  final at = DateTime.utc(2025, 12, 22, 9);

  test('first reading on a same-day boot counts as today', () {
    final t = StepTracker();
    final changed = t.apply(at: at, day: day, count: 4200, bootDay: day);
    expect(changed, {day});
    expect(t.stepsOn(day), 4200);
  });

  test('first reading from an older boot only sets the baseline', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 90000, bootDay: '2025-12-15');
    expect(t.stepsOn(day), 0);
    // The next delta still counts.
    t.apply(at: at, day: day, count: 90100);
    expect(t.stepsOn(day), 100);
  });

  test('deltas accumulate per day', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 1000, bootDay: '2025-12-15');
    t.apply(at: at, day: day, count: 1600);
    expect(t.stepsOn(day), 600);
    t.apply(at: at, day: '2025-12-23', count: 2400);
    expect(t.stepsOn('2025-12-23'), 800);
    expect(t.stepsOn(day), 600);
  });

  test('a counter reset adds the new total, never goes negative', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 5000, bootDay: '2025-12-20');
    t.apply(at: at, day: day, count: 200); // reboot
    expect(t.stepsOn(day), 200);
    t.apply(at: at, day: day, count: 350);
    expect(t.stepsOn(day), 350);
  });

  test('steps spanning skipped days are recorded nowhere', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 1000, bootDay: day);
    // The app was not opened for 3 days: the delta covers days we
    // cannot split, so it is not dumped on today.
    t.apply(at: DateTime.utc(2025, 12, 25, 9), day: '2025-12-25', count: 5000);
    expect(t.stepsOn('2025-12-25'), 0);
    expect(t.stepsOn(day), 1000);
    // The baseline moved, so counting resumes from the new total.
    t.apply(at: DateTime.utc(2025, 12, 25, 10), day: '2025-12-25', count: 5100);
    expect(t.stepsOn('2025-12-25'), 100);
  });

  test('a reset after skipped days only counts a fresh boot', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 1000, bootDay: day);
    // Rebooted 3 days ago while the app was closed: the counter spans
    // days we cannot split.
    t.apply(
      at: DateTime.utc(2025, 12, 25, 9),
      day: '2025-12-25',
      count: 700,
      bootDay: '2025-12-22',
    );
    expect(t.stepsOn('2025-12-25'), 0);
    // A reboot today counts as today.
    t.apply(
      at: DateTime.utc(2025, 12, 25, 10),
      day: '2025-12-25',
      count: 50,
      bootDay: '2025-12-25',
    );
    expect(t.stepsOn('2025-12-25'), 50);
  });

  test('missing days stay at zero', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 10, bootDay: day);
    expect(t.stepsOn('2025-12-01'), 0);
    expect(t.days.containsKey('2025-12-01'), isFalse);
  });

  test('state survives a JSON round trip', () {
    final t = StepTracker();
    t.apply(at: at, day: day, count: 5000, bootDay: '2025-12-20');
    t.apply(at: at, day: day, count: 5600);
    final back = StepTracker.fromJson(t.toJson());
    expect(back.stepsOn(day), 600);
    expect(back.lastCount, 5600);
    back.apply(at: at, day: day, count: 5700);
    expect(back.stepsOn(day), 700);
  });

  test('corrupt state decodes to an empty tracker', () {
    expect(StepTracker.fromJson('not json').days, isEmpty);
    expect(StepTracker.fromJson('{"days": 5}').days, isEmpty);
  });
}
