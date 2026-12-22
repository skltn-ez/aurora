/// Money rules (bills without a reminder, categories near their limit) and
/// the food rule (calories clearly off the goal on most recent logged days).
library;

import '../../data/data.dart';
import 'checkin_action.dart';
import 'checkin_facts.dart';

/// Unsettled bills due within three days that have no reminder yet.
List<SuggestionCandidate> billReminderRule(CheckInFacts f) {
  final out = <SuggestionCandidate>[];
  for (final b in f.bills) {
    final days = daysBetween(f.today, b.dueDay);
    if (days < 0 || days > 3) continue;
    if (b.taskId != null) continue;
    final wanted = 'pay ${b.title}'.trim().toLowerCase();
    final hasTask = f.tasks.any(
      (t) => !t.done && t.title.trim().toLowerCase() == wanted,
    );
    if (hasTask) continue;
    final when = switch (days) {
      0 => 'today',
      1 => 'tomorrow',
      _ => 'in $days days',
    };
    out.add(
      SuggestionCandidate(
        key: 'bill:${b.id}',
        group: 'money',
        kind: 'money',
        title: 'Set a reminder for ${b.title}',
        sentence: '${b.title} is due $when and has no reminder.',
        lockText: 'A bill is due soon.',
        rank: 5,
        day: b.dueDay,
        action: CreateBillReminder(
          billId: b.id,
          billTitle: b.title,
          dueDay: b.dueDay,
        ),
      ),
    );
  }
  return out;
}

/// A category that has used 85% or more of its monthly limit, with more
/// than seven days left in the month.
List<SuggestionCandidate> categoryLimitRule(CheckInFacts f) {
  final month = monthKey(f.today);
  final dayOfMonth = int.parse(f.today.substring(8, 10));
  final year = int.parse(f.today.substring(0, 4));
  final monthNo = int.parse(f.today.substring(5, 7));
  final daysLeft = daysInMonth(year, monthNo) - dayOfMonth;
  if (daysLeft <= 7) return const [];

  final out = <SuggestionCandidate>[];
  for (final c in f.categories) {
    final limit = c.monthlyLimitMinor;
    if (limit == null || limit <= 0) continue;
    var spent = 0;
    for (final t in f.monthExpenses) {
      if (t.categoryId == c.id && monthKey(t.day) == month) {
        spent += t.amountMinor;
      }
    }
    if (spent * 100 < limit * 85) continue;
    final percent = spent * 100 ~/ limit;
    // Raise the limit by 15% and round up to a whole unit (100 minor).
    final target = limit * 115 ~/ 100;
    final to = ((target + 99) ~/ 100) * 100;
    out.add(
      SuggestionCandidate(
        key: 'category:${c.id}:$month',
        group: 'money',
        kind: 'money',
        title: 'Change the ${c.name} limit',
        sentence:
            '${c.name} is at $percent% of its limit with $daysLeft days '
            'left this month.',
        lockText: 'A spending limit is getting close.',
        rank: 15,
        action: SetCategoryLimit(categoryId: c.id, from: limit, to: to),
      ),
    );
  }
  return out;
}

/// Calories clearly over (above 115%) or under (below 70%) the goal on at
/// least 3 of the last 5 logged days. Needs at least 3 logged days.
List<SuggestionCandidate> calorieGoalRule(CheckInFacts f) {
  final totals = <String, int>{};
  final itemsByMeal = <String, List<MealItem>>{};
  for (final i in f.mealItems) {
    itemsByMeal.putIfAbsent(i.mealId, () => []).add(i);
  }
  for (final m in f.meals) {
    final items = itemsByMeal[m.id];
    if (items == null || items.isEmpty) continue;
    var kcal = 0.0;
    for (final i in items) {
      kcal += i.kcal * i.servings;
    }
    totals[m.day] = (totals[m.day] ?? 0) + kcal.round();
  }
  final days = totals.keys.toList()..sort((a, b) => b.compareTo(a));
  if (days.length < 3) return const [];
  final last = days.take(5).toList();
  final goal = f.kcalGoal;
  final over = last.where((d) => totals[d]! * 100 > goal * 115).length;
  final under = last.where((d) => totals[d]! * 100 < goal * 70).length;
  final String dir;
  final int count;
  if (over >= 3) {
    dir = 'over';
    count = over;
  } else if (under >= 3) {
    dir = 'under';
    count = under;
  } else {
    return const [];
  }
  final sum = last.fold<int>(0, (a, d) => a + totals[d]!);
  final average = (sum / last.length / 50).round() * 50;
  if (average == goal || average <= 0) return const [];
  return [
    SuggestionCandidate(
      key: 'calories:$dir',
      group: 'food',
      kind: 'food',
      title: 'Adjust your calorie goal',
      sentence:
          'Calories were $dir your goal on $count of the last '
          '${last.length} logged days.',
      rank: 35,
      action: SetCalorieGoal(from: goal, to: average),
    ),
  ];
}
