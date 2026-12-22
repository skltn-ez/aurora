import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/platform/calendar/calendar.dart';

// Phone calendars are matched to a connectable provider by account type.
// Anything that is not Google or Outlook/Exchange is the phone's own.

void main() {
  test('Google accounts match com.google only', () {
    expect(calendarProviderOf('com.google'), 'google');
    expect(calendarProviderOf('COM.GOOGLE'), 'google');
  });

  test('Microsoft, Outlook and Exchange accounts are Outlook', () {
    expect(calendarProviderOf('com.microsoft.office.outlook'), 'outlook');
    expect(calendarProviderOf('com.microsoft.exchange'), 'outlook');
    expect(calendarProviderOf('com.outlook.calendar'), 'outlook');
    expect(calendarProviderOf('com.android.exchange'), 'outlook');
    // Gmail's Exchange accounts are Exchange, not Google.
    expect(calendarProviderOf('com.google.android.gm.exchange'), 'outlook');
  });

  test('every other calendar is the phone calendar', () {
    expect(calendarProviderOf('LOCAL'), 'phone');
    expect(calendarProviderOf(''), 'phone');
    expect(calendarProviderOf('com.samsung.android.calendar'), 'phone');
    expect(calendarProviderOf('com.googlemail.something'), 'phone');
  });
}
