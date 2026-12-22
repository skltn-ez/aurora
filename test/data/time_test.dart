import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('day math', () {
    test('dayKey, addDays, daysBetween across month end', () {
      expect(dayKey(DateTime.utc(2025, 1, 31)), '2025-01-31');
      expect(addDays('2025-01-31', 1), '2025-02-01');
      expect(addDays('2025-03-01', -1), '2025-02-28');
      expect(addDays('2024-02-28', 1), '2024-02-29'); // leap year
      expect(daysBetween('2025-01-30', '2025-02-02'), 3);
      expect(daysBetween('2025-02-02', '2025-01-30'), -3);
      expect(weekdayOf('2025-01-30'), 3); // Thursday
      expect(weekdayOf('2025-02-01'), 5); // Saturday
      expect(isValidDayKey('2025-02-30'), isFalse);
      expect(isValidDayKey('2025-12-22'), isTrue);
    });

    test('clockText matches the design format', () {
      expect(clockText(540), '9:00 am');
      expect(clockText(0), '12:00 am');
      expect(clockText(720), '12:00 pm');
      expect(clockText(1320), '10:00 pm');
    });
  });

  group('repeat rules', () {
    test('daily occurs every day including across month end', () {
      expect(
        occurrenceDays(
          RepeatRule.daily,
          '2025-01-30',
          '2025-01-30',
          '2025-02-02',
        ),
        ['2025-01-30', '2025-01-31', '2025-02-01', '2025-02-02'],
      );
    });

    test('weekdays skips the weekend across month end', () {
      // Anchor Saturday 2025-02-01; window covers Fri Jan 31 -> Mon Feb 3.
      // Jan 31 is before the anchor, so it does not occur.
      expect(
        occurrenceDays(
          RepeatRule.weekdays,
          '2025-02-01',
          '2025-01-31',
          '2025-02-04',
        ),
        ['2025-02-03', '2025-02-04'],
      );
    });

    test('weekly lands on the anchor weekday across month end', () {
      // Anchor Thursday 2025-01-30 -> Thursdays Jan 30 and Feb 6.
      expect(
        occurrenceDays(
          RepeatRule.weekly,
          '2025-01-30',
          '2025-01-28',
          '2025-02-10',
        ),
        ['2025-01-30', '2025-02-06'],
      );
    });

    test('days before the anchor never occur', () {
      expect(
        occurrenceDays(
          RepeatRule.daily,
          '2025-02-01',
          '2025-01-30',
          '2025-02-02',
        ),
        ['2025-02-01', '2025-02-02'],
      );
      expect(occursOn(RepeatRule.never, '2025-02-01', '2025-02-01'), isTrue);
      expect(occursOn(RepeatRule.never, '2025-02-01', '2025-02-02'), isFalse);
    });
  });

  group('wall-clock resolution across DST', () {
    // US Eastern 2025: EST (-300) until Mar 9 07:00Z, EDT (-240) until
    // Nov 2 06:00Z, then EST again.
    final zones = StepZone([
      (DateTime.utc(2025), -300),
      (DateTime.utc(2025, 3, 9, 7), -240),
      (DateTime.utc(2025, 11, 2, 6), -300),
    ]);

    test('9:00 stays 9:00 local across spring forward', () {
      final before = resolveLocal('US/Eastern', '2025-03-08', 540, zones);
      final after = resolveLocal('US/Eastern', '2025-03-09', 540, zones);
      expect(before, DateTime.utc(2025, 3, 8, 14, 0)); // 9:00 EST
      expect(after, DateTime.utc(2025, 3, 9, 13, 0)); // 9:00 EDT
      expect(dayInZone(before, 'US/Eastern', zones), '2025-03-08');
      expect(dayInZone(after, 'US/Eastern', zones), '2025-03-09');
      expect(minuteOfDayInZone(after, 'US/Eastern', zones), 540);
    });

    test('9:00 stays 9:00 local across fall back', () {
      final before = resolveLocal('US/Eastern', '2025-11-01', 540, zones);
      final after = resolveLocal('US/Eastern', '2025-11-03', 540, zones);
      expect(before, DateTime.utc(2025, 11, 1, 13, 0)); // 9:00 EDT
      expect(after, DateTime.utc(2025, 11, 3, 14, 0)); // 9:00 EST
      expect(minuteOfDayInZone(after, 'US/Eastern', zones), 540);
    });
  });
}
