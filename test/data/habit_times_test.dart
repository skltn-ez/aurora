import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every hour in the daytime rings 15 times, first and last included', () {
    final times = habitReminderTimes(480, 60, 1320);
    expect(times, hasLength(15));
    expect(times.first, 480);
    expect(times.last, 1320);
    expect(habitReminderText(480, 60, 1320), 'every hour, 8:00 am to 10:00 pm');
  });

  test('one reminder stays one reminder', () {
    expect(habitReminderTimes(1080, null, null), [1080]);
    expect(habitReminderText(1080, null, null), '6:00 pm');
    expect(habitReminderTimes(null, 60, 1320), isEmpty);
    expect(habitReminderText(null, 60, 1320), isNull);
  });

  test('odd values never ring all night or every minute', () {
    expect(cleanHabitRepeat(480, 1, 1320), (every: 15, until: 1320));
    expect(cleanHabitRepeat(480, 0, 1320), isNull);
    expect(habitReminderTimes(480, 1440, 1320), [480]);
    expect(cleanHabitRepeat(480, -60, 1320), isNull);
    expect(cleanHabitRepeat(1320, 60, 480), isNull);
    expect(cleanHabitRepeat(480, 60, null), (every: 60, until: 1320));
    expect(habitReminderTimes(480, 60, 5000).last, lessThan(1440));
  });

  test('the gap is written the way people say it', () {
    expect(habitEveryText(60), 'every hour');
    expect(habitEveryText(120), 'every 2 hours');
    expect(habitEveryText(45), 'every 45 min');
    expect(habitEveryText(90), 'every 1 hour 30 min');
  });
}
