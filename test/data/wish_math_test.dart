import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

WishEntryValue entry(int amount, String month, {bool start = false}) =>
    WishEntryValue(amountMinor: amount, month: month, start: start);

void main() {
  test('saved includes Saved already and takes backs', () {
    expect(
      wishSavedMinor([
        entry(1200000, '2026-11'),
        entry(500000, '2026-12', start: true),
        entry(-200000, '2026-12'),
      ]),
      1500000,
    );
  });

  test('aside includes this month only and excludes Saved already', () {
    final entries = [
      entry(1200000, '2026-11'),
      entry(400000, '2026-12'),
      entry(500000, '2026-12', start: true),
      entry(-100000, '2026-12'),
      entry(-1200000, '2026-12'),
    ];
    expect(wishAsideMinor(entries, '2026-12'), -900000);
    expect(wishAsideMinor(entries, '2026-11'), 1200000);
    expect(wishAsideMinor(entries, '2027-01'), 0);
  });

  test('time plan divides what was left at the start of the month', () {
    final plan = calculateWishPlan(
      priceMinor: 4000000,
      plan: 'time',
      currentMonth: '2026-12',
      targetMonth: '2027-06',
      entries: [entry(1200000, '2026-11'), entry(400000, '2026-12')],
    );
    expect(plan.savedMinor, 1600000);
    expect(plan.thisMonthMinor, 400000);
    expect(plan.startOfMonthLeftMinor, 2800000);
    expect(plan.leftMinor, 2400000);
    expect(plan.months, 7);
    expect(plan.monthlyNeedMinor, 400000);
    expect(plan.toGoThisMonthMinor, 0);
    expect(plan.ready, isFalse);
  });

  test('time save rounds up to a whole currency unit', () {
    final plan = calculateWishPlan(
      priceMinor: 28500,
      plan: 'time',
      currentMonth: '2026-12',
      targetMonth: '2027-01',
    );
    expect(plan.months, 2);
    expect(plan.monthlyNeedMinor, 14300);
  });

  test('a past or current target counts as one month', () {
    final past = calculateWishPlan(
      priceMinor: 100050,
      plan: 'time',
      currentMonth: '2026-12',
      targetMonth: '2026-01',
    );
    expect(past.months, 1);
    expect(past.monthlyNeedMinor, 100100);

    final same = calculateWishPlan(
      priceMinor: 10000,
      plan: 'time',
      currentMonth: '2026-12',
      targetMonth: '2026-12',
    );
    expect(same.months, 1);
    expect(same.monthlyNeedMinor, 10000);
  });

  test('amount plan works out months from the monthly amount', () {
    final plan = calculateWishPlan(
      priceMinor: 4000000,
      plan: 'amount',
      currentMonth: '2026-12',
      monthlyMinor: 400000,
      entries: [entry(1200000, '2026-11'), entry(400000, '2026-12')],
    );
    expect(plan.months, 7);
    expect(plan.monthlyNeedMinor, 400000);

    final short = calculateWishPlan(
      priceMinor: 1500,
      plan: 'amount',
      currentMonth: '2026-12',
      monthlyMinor: 5000,
    );
    expect(short.months, 1);
    expect(short.monthlyNeedMinor, 1500);
  });

  test('take back and start entries still give the start of month', () {
    final plan = calculateWishPlan(
      priceMinor: 2000000,
      plan: 'time',
      currentMonth: '2026-12',
      targetMonth: '2026-12',
      entries: [
        entry(1000000, '2026-11'),
        entry(500000, '2026-12', start: true),
        entry(-200000, '2026-12'),
      ],
    );
    expect(plan.savedMinor, 1300000);
    expect(plan.thisMonthMinor, -200000);
    expect(plan.startOfMonthLeftMinor, 500000);
    expect(plan.monthlyNeedMinor, 500000);
  });

  test('month start is zero aside when the month changes', () {
    final entries = [entry(400000, '2026-12')];
    final plan = calculateWishPlan(
      priceMinor: 1200000,
      plan: 'time',
      currentMonth: '2027-01',
      targetMonth: '2027-01',
      entries: entries,
    );
    expect(plan.thisMonthMinor, 0);
    expect(plan.savedMinor, 400000);
    expect(plan.startOfMonthLeftMinor, 800000);
  });

  test('usual spending averages three full months with data', () {
    expect(
      usualSpendingMinor({
        '2026-09': 2000000,
        '2026-10': 3000000,
        '2026-11': 4000000,
      }, currentMonth: '2026-12'),
      3000000,
    );
    // The current month and empty months are not "full months with data".
    expect(
      usualSpendingMinor({
        '2026-10': 1000000,
        '2026-11': 0,
        '2026-12': 9900000,
      }, currentMonth: '2026-12'),
      1000000,
    );
    expect(
      usualSpendingMinor({'2026-12': 100}, currentMonth: '2026-12'),
      isNull,
    );
  });

  test('roomFor and smallest months to fit', () {
    expect(
      roomForMinor(
        budgetMinor: 3500000,
        usualMinor: 2700000,
        otherMonthlyNeedsMinor: [400000, 200000],
      ),
      200000,
    );
    // Without a usual figure only the whole budget limits a plan.
    expect(
      roomForMinor(budgetMinor: 3500000, otherMonthlyNeedsMinor: [3400000]),
      100000,
    );
    expect(smallestMonthsToFit(2800000, 400000), 7);
    expect(smallestMonthsToFit(2800000, 0), isNull);
    expect(smallestMonthsToFit(0, 0), 0);
  });
}
