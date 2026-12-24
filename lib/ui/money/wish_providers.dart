/// Riverpod views for the Wishlist page and its sheets.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import 'money_format.dart';
import 'money_providers.dart';

/// One wish with its live plan and entries.
class WishView {
  const WishView({
    required this.wish,
    required this.plan,
    required this.entries,
    required this.month,
    required this.readyMonth,
  });

  final Wish wish;
  final WishPlan plan;
  final List<WishEntry> entries;

  /// The `yyyy-MM` this view was worked out in.
  final String month;

  /// The `yyyy-MM` the plan finishes in.
  final String readyMonth;

  bool get done => wish.doneDay != null;
}

/// Everything the Wishlist page shows, worked out once per change.
class WishlistData {
  const WishlistData({
    required this.wishes,
    required this.active,
    required this.bought,
    required this.month,
    required this.today,
    required this.savedTotalMinor,
    required this.monthNeedMinor,
    required this.monthToGoMinor,
    required this.roomMinor,
    required this.leftThisMonthMinor,
  });

  final List<WishView> wishes;
  final List<WishView> active;
  final List<WishView> bought;
  final String month;
  final String today;
  final int savedTotalMinor;
  final int monthNeedMinor;
  final int monthToGoMinor;

  /// Room for one more wish after usual spending and every active plan.
  final int roomMinor;
  final int leftThisMonthMinor;

  /// Room the active plans have together, before their own needs.
  int get wishesRoomMinor => roomMinor + monthNeedMinor;
  bool get over => active.isNotEmpty && monthNeedMinor > wishesRoomMinor;
}

final wishWishesProvider = StreamProvider.autoDispose<List<Wish>>((ref) {
  ref.watch(dayKeyProvider);
  return ref.watch(wishRepositoryProvider).watchWishes();
});

final wishEntriesProvider = StreamProvider.autoDispose<List<WishEntry>>((ref) {
  ref.watch(dayKeyProvider);
  return ref.watch(wishRepositoryProvider).watchEntries();
});

final wishlistProvider = FutureProvider.autoDispose<WishlistData>((ref) async {
  final String today =
      ref.watch(dayKeyProvider).value ?? ref.watch(appClockProvider).today();
  final String month = today.substring(0, 7);
  final List<Wish> wishes = await ref.watch(wishWishesProvider.future);
  final List<WishEntry> entries = await ref.watch(wishEntriesProvider.future);
  final MonthBudget budget = await ref.watch(monthBudgetProvider.future);
  final WishRepository repo = ref.watch(wishRepositoryProvider);
  final int? usual = await repo.usualSpending();

  final List<WishView> views = <WishView>[];
  for (final Wish wish in wishes) {
    final List<WishEntry> mine = entries
        .where((WishEntry e) => e.wishId == wish.id)
        .toList(growable: false);
    final WishPlan plan = calculateWishPlan(
      priceMinor: wish.priceMinor,
      plan: wish.plan,
      currentMonth: month,
      targetMonth: wish.targetMonth,
      monthlyMinor: wish.monthlyMinor,
      entries: <WishEntryValue>[
        for (final WishEntry e in mine)
          WishEntryValue(
            amountMinor: e.amountMinor,
            month: e.month,
            start: e.start,
          ),
      ],
    );
    final String readyMonth = wish.plan == 'time' && wish.targetMonth != null
        ? wish.targetMonth!
        : wishAddMonths(month, plan.months - 1);
    views.add(
      WishView(
        wish: wish,
        plan: plan,
        entries: mine,
        month: month,
        readyMonth: readyMonth,
      ),
    );
  }
  final List<WishView> active = views
      .where((WishView v) => !v.done)
      .toList(growable: false);
  final List<WishView> bought = views
      .where((WishView v) => v.done)
      .toList(growable: false);

  final int needs = active.fold<int>(
    0,
    (int sum, WishView v) => sum + v.plan.monthlyNeedMinor,
  );
  final int room = roomForMinor(
    budgetMinor: budget.budgetMinor,
    usualMinor: usual,
    otherMonthlyNeedsMinor: active.map((WishView v) => v.plan.monthlyNeedMinor),
  );
  return WishlistData(
    wishes: views,
    active: active,
    bought: bought,
    month: month,
    today: today,
    savedTotalMinor: active.fold<int>(
      0,
      (int sum, WishView v) => sum + v.plan.savedMinor,
    ),
    monthNeedMinor: needs,
    monthToGoMinor: active.fold<int>(
      0,
      (int sum, WishView v) => sum + v.plan.toGoThisMonthMinor,
    ),
    roomMinor: room,
    leftThisMonthMinor: budget.leftMinor,
  );
});

/// Reads one wish's view, or null while it loads or when it is gone.
WishView? wishViewOf(WishlistData data, String id) {
  for (final WishView view in data.wishes) {
    if (view.wish.id == id) return view;
  }
  return null;
}

/// `2026-06` as `June 2026`.
String wishMonthLabel(String month) {
  final List<String> parts = month.split('-');
  if (parts.length != 2) return month;
  final int m = int.tryParse(parts[1]) ?? 0;
  if (m < 1 || m > 12) return month;
  return '${monthNames[m - 1]} ${parts[0]}';
}
