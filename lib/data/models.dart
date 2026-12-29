/// Read models returned by repositories. Drift rows are wrapped so screens get
/// occurrence-expanded, ready-to-render data instead of raw tables.
library;

import 'aurora_database.dart';

/// A task occurrence on one calendar day. Repeating tasks produce one of these
/// per matching day; one-off tasks produce exactly one.
class TaskOccurrence {
  const TaskOccurrence({
    required this.task,
    required this.day,
    required this.done,
    required this.repeats,
  });

  final Task task;

  /// The `yyyy-MM-dd` day this occurrence belongs to.
  final String day;
  final bool done;

  /// True when the task has a repeat rule.
  final bool repeats;

  /// Minute-of-day of the occurrence, null when the task has no time.
  int? get timeMinutes => task.timeMinutes;

  /// IANA zone the wall time is read in (task's, else the settings zone).
  String? get timeZone => task.timeZone;
}

/// One row of the merged agenda: a timed task occurrence or a calendar event.
class AgendaItem {
  const AgendaItem({
    required this.key,
    required this.title,
    required this.day,
    required this.isEvent,
    this.startMinutes,
    this.endMinutes,
    this.allDay = false,
    this.timeZone,
    this.sourceAccount,
    this.taskId,
    this.eventId,
    this.eventIds = const <String>[],
    this.sourceCalendarIds = const <String>[],
    this.done = false,
    this.reminderLeadMinutes = 0,
    this.location,
  });

  final String key;
  final String title;
  final String day;
  final bool isEvent;
  final int? startMinutes;
  final int? endMinutes;
  final bool allDay;
  final String? timeZone;
  final String? sourceAccount;
  final String? taskId;
  final String? eventId;

  /// Every stored row that makes up this event (one event in several
  /// calendars, or copies). [eventId] is the first of them. Empty for tasks.
  final List<String> eventIds;

  /// The calendar ids the event's rows came from, without repeats. Empty for
  /// tasks. Names are looked up in the UI, never shown raw.
  final List<String> sourceCalendarIds;
  final bool done;
  final int reminderLeadMinutes;

  /// Where an event is: the place the user typed, or the calendar's.
  final String? location;
}

/// One day in a habit's 28-day grid.
class HabitDayCell {
  const HabitDayCell({
    required this.day,
    required this.planned,
    required this.done,
  });

  final String day;
  final bool planned;
  final bool done;
}

/// Streak plus the 28-day grid for one habit, ending today.
class HabitProgress {
  const HabitProgress({
    required this.habitId,
    required this.streak,
    required this.grid,
    required this.doneToday,
  });

  final String habitId;

  /// Consecutive planned days completed, counting back from today (or the
  /// most recent planned day).
  final int streak;

  /// 28 cells, oldest first, today last.
  final List<HabitDayCell> grid;
  final bool doneToday;
}

/// Nutrition totals for one day (or week) across all meals.
class FoodTotals {
  const FoodTotals({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  const FoodTotals.zero() : kcal = 0, proteinG = 0, carbsG = 0, fatG = 0;

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;

  FoodTotals operator +(FoodTotals other) => FoodTotals(
    kcal: kcal + other.kcal,
    proteinG: proteinG + other.proteinG,
    carbsG: carbsG + other.carbsG,
    fatG: fatG + other.fatG,
  );
}

/// Spending of one category in the current month.
class CategorySpend {
  const CategorySpend({
    required this.category,
    required this.spentMinor,
    required this.limitMinor,
  });

  final Category category;
  final int spentMinor;

  /// Null when the category has no monthly limit.
  final int? limitMinor;
}

/// The current month's budget: limits vs. what was spent, with what is left
/// per remaining day.
class MonthBudget {
  const MonthBudget({
    required this.month,
    required this.budgetMinor,
    required this.spentMinor,
    required this.asideMinor,
    required this.leftMinor,
    required this.daysLeft,
    required this.perDayMinor,
    required this.categories,
  });

  /// `yyyy-MM`.
  final String month;
  final int budgetMinor;
  final int spentMinor;

  /// Money set aside for wishes in this month, including corrections and
  /// bought wishes, excluding "Saved already".
  final int asideMinor;
  final int leftMinor;

  /// Days from today through month end, today included.
  final int daysLeft;
  final int perDayMinor;
  final List<CategorySpend> categories;
}

/// A meal with its items, as screens show it.
class MealBundle {
  const MealBundle({required this.meal, required this.items});

  final Meal meal;
  final List<MealItem> items;
}

/// One bar of the weekly insights chart.
class DayAmount {
  const DayAmount({required this.day, required this.amount});

  /// `yyyy-MM-dd`.
  final String day;
  final double amount;
}

/// A row of the Analytics change history.
class ChangeEntry {
  const ChangeEntry({
    required this.id,
    required this.seq,
    required this.atUtc,
    required this.day,
    required this.who,
    required this.kind,
    required this.summary,
    required this.undone,
    this.undoOf,
    this.earlierIds = const <String>[],
  });

  final String id;
  final int seq;
  final String atUtc;
  final String day;

  /// 'user' or 'aurora'.
  final String who;

  /// 'task', 'habit', 'food', 'money', 'calendar', 'settings' or 'memory'.
  final String kind;
  final String summary;
  final bool undone;

  /// The change this row undid, when it is an undo row. Screens hide Undo
  /// on those rows.
  final String? undoOf;

  /// Earlier steps of the same adjustment that this entry stands for, newest
  /// first. Undo goes back to before the oldest of them.
  final List<String> earlierIds;
}

/// Analytics totals: changes per day for the last 7 days and per kind.
class AnalyticsSummary {
  const AnalyticsSummary({
    required this.total,
    required this.byAurora,
    required this.daily,
    required this.byKind,
  });

  final int total;
  final int byAurora;

  /// 7 entries, oldest first, ending today (local days).
  final List<int> daily;
  final Map<String, int> byKind;
}

/// The changes one user action made, newest first.
class UndoableAction {
  const UndoableAction(this.changeIds);
  final List<String> changeIds;
  bool get isEmpty => changeIds.isEmpty;
}

/// Result of asking the repository to undo a change-log row.
sealed class UndoResult {
  const UndoResult();
}

/// The undo ran; the entity is back to its previous state.
final class UndoApplied extends UndoResult {
  const UndoApplied(this.changeId);
  final String changeId;
}

/// This row was already undone; calling again is a safe no-op.
final class UndoAlreadyDone extends UndoResult {
  const UndoAlreadyDone(this.changeId);
  final String changeId;
}

/// A later change already touched the same entity, so undo was refused.
final class UndoConflict extends UndoResult {
  const UndoConflict(this.changeId, this.reason);
  final String changeId;
  final String reason;
}

/// No change-log row has this id.
final class UndoNotFound extends UndoResult {
  const UndoNotFound(this.changeId);
  final String changeId;
}
