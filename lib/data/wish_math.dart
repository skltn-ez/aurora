/// Pure wishlist arithmetic: savings, plan needs, month aside and room.
///
/// Everything here works in whole minor units, so no value is ever rounded
/// into a double on its way to storage.
library;

/// The part of a wish entry the arithmetic needs.
class WishEntryValue {
  const WishEntryValue({
    required this.amountMinor,
    required this.month,
    this.start = false,
  });

  /// Negative for a take back or money returned to the budget.
  final int amountMinor;

  /// `yyyy-MM` the entry counts against.
  final String month;

  /// True for "Saved already": never part of the monthly aside.
  final bool start;
}

/// Saved towards a wish: every entry, "Saved already" included.
int wishSavedMinor(Iterable<WishEntryValue> entries) =>
    entries.fold(0, (sum, entry) => sum + entry.amountMinor);

/// Money set aside in [month], excluding "Saved already" entries.
int wishAsideMinor(Iterable<WishEntryValue> entries, String month) => entries
    .where((entry) => !entry.start && entry.month == month)
    .fold(0, (sum, entry) => sum + entry.amountMinor);

/// Whole currency units up from [minor] (1 currency unit = 100 minor units).
int ceilToWholeCurrency(int minor) {
  if (minor <= 0) return 0;
  return ((minor + 99) ~/ 100) * 100;
}

/// Months from [fromMonth] through [toMonth], both inclusive. A target in the
/// past or the same month counts as one month.
int wishMonthsLeft(String fromMonth, String? toMonth) {
  if (toMonth == null) return 1;
  final from = _monthIndex(fromMonth);
  final to = _monthIndex(toMonth);
  final months = to - from + 1;
  return months < 1 ? 1 : months;
}

/// The first day of the month [months] after [month] (months = 1 is next).
String wishAddMonths(String month, int months) {
  final index = _monthIndex(month) + months;
  final year = index ~/ 12;
  final m = index % 12 + 1;
  return '${year.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
}

int _monthIndex(String month) {
  final parts = month.split('-');
  if (parts.length != 2) throw FormatException('bad month: $month');
  return int.parse(parts[0]) * 12 + int.parse(parts[1]) - 1;
}

int _ceilDiv(int a, int b) => a <= 0 ? 0 : (a + b - 1) ~/ b;

/// The plan numbers for one wish at a point in time.
class WishPlan {
  const WishPlan({
    required this.savedMinor,
    required this.thisMonthMinor,
    required this.leftMinor,
    required this.startOfMonthLeftMinor,
    required this.months,
    required this.monthlyNeedMinor,
    required this.toGoThisMonthMinor,
    required this.ready,
  });

  final int savedMinor;

  /// Entries in the current month, excluding "Saved already" and corrections.
  final int thisMonthMinor;

  /// What is still needed now, never below zero.
  final int leftMinor;

  /// What was left at the start of this month, before this month's entries.
  final int startOfMonthLeftMinor;

  /// Months left on the plan, at least one.
  final int months;

  /// The whole-currency-unit (or stored monthly) amount to set aside a month.
  final int monthlyNeedMinor;

  /// How much more to set aside this month to stay on track.
  final int toGoThisMonthMinor;
  final bool ready;
}

/// Work out [WishPlan] for one wish.
WishPlan calculateWishPlan({
  required int priceMinor,
  required String plan,
  required String currentMonth,
  String? targetMonth,
  int? monthlyMinor,
  Iterable<WishEntryValue> entries = const [],
}) {
  final saved = wishSavedMinor(entries);
  final thisMonth = wishAsideMinor(entries, currentMonth);
  final leftRaw = priceMinor - saved;
  final left = leftRaw < 0 ? 0 : leftRaw;
  final startLeftRaw = priceMinor - saved + thisMonth;
  final startLeft = startLeftRaw < 0 ? 0 : startLeftRaw;

  int months;
  int need;
  if (plan == 'amount') {
    final monthly = monthlyMinor ?? 0;
    months = monthly > 0 ? _ceilDiv(startLeft, monthly) : 1;
    if (months < 1) months = 1;
    need = monthly > 0 && monthly < startLeft ? monthly : startLeft;
  } else {
    months = wishMonthsLeft(currentMonth, targetMonth);
    need = ceilToWholeCurrency(_ceilDiv(startLeft, months));
  }

  final toGoRaw = need - thisMonth;
  final toGo = toGoRaw < 0 ? 0 : (toGoRaw > left ? left : toGoRaw);
  return WishPlan(
    savedMinor: saved,
    thisMonthMinor: thisMonth,
    leftMinor: left,
    startOfMonthLeftMinor: startLeft,
    months: months,
    monthlyNeedMinor: need,
    toGoThisMonthMinor: toGo,
    ready: left == 0,
  );
}

/// The average expense of the last three full months that have data.
/// Null until at least one full month has expenses. The current month and
/// income are never included.
int? usualSpendingMinor(
  Map<String, int> expensesByMonth, {
  required String currentMonth,
}) {
  final full =
      expensesByMonth.entries
          .where((e) => e.key.compareTo(currentMonth) < 0 && e.value > 0)
          .toList()
        ..sort((a, b) => b.key.compareTo(a.key));
  if (full.isEmpty) return null;
  final months = full.take(3).toList();
  var total = 0;
  for (final month in months) {
    total += month.value;
  }
  // Round to the nearest minor unit with integer arithmetic.
  return (total + months.length ~/ 2) ~/ months.length;
}

/// Monthly room for one wish after usual spending and the other unbought
/// wishes. When [usualMinor] is null, only the whole budget limits a plan.
int roomForMinor({
  required int budgetMinor,
  int? usualMinor,
  Iterable<int> otherMonthlyNeedsMinor = const [],
}) {
  var room = budgetMinor - (usualMinor ?? 0);
  for (final need in otherMonthlyNeedsMinor) {
    room -= need;
  }
  return room;
}

/// The smallest number of months that fits [leftMinor] into [roomMinor].
/// Null when there is no positive room and something is still left.
int? smallestMonthsToFit(int leftMinor, int roomMinor) {
  if (leftMinor <= 0) return 0;
  if (roomMinor <= 0) return null;
  return _ceilDiv(leftMinor, roomMinor);
}
