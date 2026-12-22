/// Money text: amounts are integer minor units (1 rupee = 100 minor), typed
/// amounts are parsed without floating point, and dates read as the design
/// writes them.
library;

import '../../data/data.dart';

/// Largest amount the app accepts, in whole units (twelve digits).
const int maxAmountMajor = 999999999999;

/// Result of reading a typed amount.
sealed class AmountResult {
  const AmountResult();
}

final class AmountOk extends AmountResult {
  const AmountOk(this.minor);

  /// Positive integer minor units.
  final int minor;
}

final class AmountError extends AmountResult {
  const AmountError(this.message);

  /// Plain sentence to show under the field.
  final String message;
}

/// Grouped digits: western `1,234,567` or South Asian `12,34,567` (a last
/// group of three, then groups of two), or plain digits.
final RegExp _amountShape = RegExp(
  r'^(\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3}|\d*)(?:\.(\d*))?$',
);

/// Reads what the person typed, such as `1,200.50`, `1,00,000`, `450` or
/// `12.5`. South Asian grouping (`12,34,567.50`) is accepted; stray commas
/// like `1,2,3` or `12,50` are not.
///
/// Rejects zero, negative numbers, more than two decimals, and text that is
/// not a number. Works on digit strings only, so no rounding can happen.
AmountResult parseAmount(String input) {
  final String text = input.trim().replaceAll(' ', '');
  if (text.isEmpty) {
    return const AmountError('Type an amount first.');
  }
  if (text.startsWith('-') || text.startsWith('\u2212')) {
    return const AmountError(
      'Amounts are positive. Choose Expense or Income instead.',
    );
  }
  final String body = text.startsWith('+') ? text.substring(1) : text;
  final RegExpMatch? match = _amountShape.firstMatch(body);
  if (match == null || body == '.' || body.isEmpty) {
    return const AmountError(
      'Type only the number, like 1,200.50. Letters and symbols do not count.',
    );
  }
  final String wholeText = (match.group(1) ?? '').replaceAll(',', '');
  final String fracText = match.group(2) ?? '';
  if (fracText.length > 2) {
    return const AmountError('Use at most two decimal places.');
  }
  if (wholeText.length > maxAmountMajor.toString().length) {
    return const AmountError('That amount is too large.');
  }
  final int whole = wholeText.isEmpty ? 0 : int.parse(wholeText);
  final int frac = fracText.isEmpty ? 0 : int.parse(fracText.padRight(2, '0'));
  final int minor = whole * 100 + frac;
  if (minor <= 0) {
    return const AmountError('The amount must be more than zero.');
  }
  return AmountOk(minor);
}

/// `Rs 1,450`, or `Rs 1,450.50` when there are paise. Negative amounts get a
/// leading minus. Other currencies are written with no space, as the design
/// does for `$`.
String formatMinor(int minor, {String currency = 'Rs'}) {
  final bool negative = minor < 0;
  final int abs = minor.abs();
  final int major = abs ~/ 100;
  final int rest = abs % 100;
  final String grouped = major.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match m) => ',',
  );
  final String amount = rest == 0
      ? grouped
      : '$grouped.${rest.toString().padLeft(2, '0')}';
  final String prefix = currency == 'Rs' ? 'Rs ' : currency;
  return '${negative ? '-' : ''}$prefix$amount';
}

/// Whole-unit amount for a stepper, written without paise: `Rs 500`.
String formatWhole(int minor, {String currency = 'Rs'}) =>
    formatMinor(minor - minor % 100, currency: currency);

const List<String> _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// `Tuesday 22 December` for a `yyyy-MM-dd` key.
String formatLongDay(String dayKey) {
  final ({int year, int month, int day}) p = parseDay(dayKey);
  final String weekday = _weekdays[weekdayOf(dayKey)];
  return '$weekday ${p.day} ${monthNames[p.month - 1]}';
}

/// `Today`, `Yesterday`, or `22 December` for a day key, seen from [today].
String formatRelativeDay(String dayKey, String today) {
  if (dayKey == today) return 'Today';
  if (dayKey == addDays(today, -1)) return 'Yesterday';
  if (dayKey == addDays(today, 1)) return 'Tomorrow';
  final ({int year, int month, int day}) p = parseDay(dayKey);
  return '${p.day} ${monthNames[p.month - 1]}';
}

/// Last day key of the month that contains [dayKey].
String lastDayOfMonth(String dayKey) {
  final ({int year, int month, int day}) p = parseDay(dayKey);
  final int last = daysInMonth(p.year, p.month);
  return '${dayKey.substring(0, 7)}-${last.toString().padLeft(2, '0')}';
}

/// Text for "until 31 December" in the month summary.
String endOfMonthLabel(String dayKey) {
  final ({int year, int month, int day}) p = parseDay(lastDayOfMonth(dayKey));
  return '${p.day} ${monthNames[p.month - 1]}';
}
