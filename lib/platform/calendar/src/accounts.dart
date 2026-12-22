/// Which connectable provider a phone calendar belongs to, by its account
/// type. Google and Outlook/Exchange accounts are matched by type; every
/// other calendar (local, vendor, unknown) is the phone's own calendar.
library;

/// `google`, `outlook` or `phone`, for an Android account type.
String calendarProviderOf(String accountType) {
  final String t = accountType.toLowerCase();
  if (t.startsWith('com.microsoft.') ||
      t.startsWith('com.outlook.') ||
      t == 'com.android.exchange' ||
      t.contains('exchange')) {
    return 'outlook';
  }
  if (t == 'com.google') return 'google';
  return 'phone';
}
