import 'package:aurora/ui/settings/settings_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Settings list subtitles', () {
    final DateTime now = DateTime(2026, 12, 24, 9);

    test('update check day is relative to today', () {
      expect(settingsCheckedLabel(null, now), '');
      expect(
        settingsCheckedLabel(DateTime(2026, 12, 24, 7), now),
        'checked today',
      );
      expect(
        settingsCheckedLabel(DateTime(2026, 12, 23, 22), now),
        'checked yesterday',
      );
      expect(
        settingsCheckedLabel(DateTime(2026, 12, 21, 10), now),
        'checked 3 days ago',
      );
      expect(settingsVersionLabel('0.1.9', null, now), 'Version 0.1.9');
      expect(
        settingsVersionLabel('0.1.9', DateTime(2026, 12, 24, 7), now),
        'Version 0.1.9, checked today',
      );
    });

    test('appearance reads look and light or dark, without habits view', () {
      expect(
        settingsAppearanceLabel('Aurora', 'light'),
        'Aurora colours, light',
      );
      expect(settingsAppearanceLabel('Plum', 'dark'), 'Plum colours, dark');
      expect(
        settingsAppearanceLabel('Sand', 'auto'),
        'Sand colours, match phone',
      );
    });

    test('your data uses singular for one', () {
      expect(settingsDataLabel(1, 1), '1 task, 1 habit');
      expect(settingsDataLabel(2, 0), '2 tasks, 0 habits');
      expect(settingsDataLabel(0, 3), '0 tasks, 3 habits');
    });

    test('analytics covers off, none, one and many', () {
      expect(settingsAnalyticsLabel(tracking: false, total: 4), 'Not tracking');
      expect(
        settingsAnalyticsLabel(tracking: true, total: 0),
        'No changes yet',
      );
      expect(
        settingsAnalyticsLabel(tracking: true, total: 1),
        '1 change in the last 7 days',
      );
      expect(
        settingsAnalyticsLabel(tracking: true, total: 3),
        '3 changes in the last 7 days',
      );
    });

    test('reminders quiet hours use the app clock', () {
      expect(
        settingsQuietHoursLabel(true, 1320, 420),
        'Quiet 10:00 pm to 7:00 am',
      );
      expect(settingsQuietHoursLabel(false, 1320, 420), 'No quiet hours');
    });

    test('memory is empty, off, one or many', () {
      expect(settingsMemoryLabel(on: true, count: 0), 'Nothing saved yet');
      expect(settingsMemoryLabel(on: false, count: 0), 'Off');
      expect(settingsMemoryLabel(on: true, count: 1), '1 thing about you');
      expect(settingsMemoryLabel(on: true, count: 2), '2 things about you');
    });
  });
}
