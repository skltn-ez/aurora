/// Applies a check-in action through the repositories, and checks first that
/// the thing is still as the rule saw it. Run inside HistoryRepository's
/// runUndoable so the whole action can be undone as one.
library;

import 'package:drift/drift.dart';

import '../../data/data.dart';
import 'checkin_action.dart';

/// Default time for a bill reminder task: 9:00.
const int billReminderMinutes = 540;

/// Morning time used by "plan mornings": 9:00.
const int morningMinutes = 540;

class CheckInApplier {
  CheckInApplier(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _tasks = TaskRepository(db, ctx);
  late final _habits = HabitRepository(db, ctx);
  late final _settings = SettingsRepository(db, ctx);
  late final _money = MoneyRepository(db, ctx, _settings);

  /// Null when [action] can still be applied, else why it cannot.
  Future<String?> check(CheckInAction action) async {
    switch (action) {
      case MoveTasks(:final moves) || PlanMornings(:final moves):
        for (final m in moves) {
          final t = await _task(m.taskId);
          if (t == null) return 'A task was deleted.';
          if (t.done) return '${m.title} is already done.';
          if (t.day != m.fromDay || t.timeMinutes != m.fromTime) {
            return '${m.title} moved since this was suggested.';
          }
        }
        return null;
      case SetHabitReminder(:final habitId, :final from):
        final h = await (db.select(
          db.habits,
        )..where((x) => x.id.equals(habitId))).getSingleOrNull();
        if (h == null) return 'That habit was deleted.';
        if (h.reminderMinutes != from) return 'The habit time changed.';
        return null;
      case CreateBillReminder(:final billId, :final taskTitle):
        final b = await (db.select(
          db.bills,
        )..where((x) => x.id.equals(billId))).getSingleOrNull();
        if (b == null) return 'That bill was deleted.';
        if (b.settled) return 'That bill is already paid.';
        final exists =
            await (db.select(db.tasks)..where(
                  (t) => t.done.equals(false) & t.title.equals(taskTitle),
                ))
                .get();
        if (b.taskId != null || exists.isNotEmpty) {
          return 'A reminder for that bill already exists.';
        }
        return null;
      case SetCategoryLimit(:final categoryId, :final from):
        final c = await _money.categoryById(categoryId);
        if (c == null) return 'That category was deleted.';
        if (c.monthlyLimitMinor != from) return 'The limit changed.';
        return null;
      case SetCalorieGoal(:final from):
        if (await _settings.getInt(SettingKeys.kcalGoal, fallback: 2100) !=
            from) {
          return 'The calorie goal changed.';
        }
        return null;
      case OpenDay():
        return null;
    }
  }

  /// Make the change. Call [check] first, in the same transaction.
  Future<void> apply(CheckInAction action) async {
    switch (action) {
      case MoveTasks(:final moves) || PlanMornings(:final moves):
        for (final m in moves) {
          final t = await _task(m.taskId);
          if (t == null) continue;
          await _tasks.updateTask(
            t.copyWith(day: m.toDay, timeMinutes: Value(m.toTime)),
          );
        }
      case SetHabitReminder(:final habitId, :final to):
        final h = await (db.select(
          db.habits,
        )..where((x) => x.id.equals(habitId))).getSingle();
        await _habits.updateHabit(h.copyWith(reminderMinutes: Value(to)));
      case CreateBillReminder(:final taskTitle, :final dueDay):
        await _tasks.createTask(
          title: taskTitle,
          day: dueDay,
          timeMinutes: billReminderMinutes,
          source: 'aurora',
        );
      case SetCategoryLimit(:final categoryId, :final to):
        final c = (await _money.categoryById(categoryId))!;
        await _money.updateCategory(c.copyWith(monthlyLimitMinor: Value(to)));
      case SetCalorieGoal(:final to):
        await _settings.setInt(SettingKeys.kcalGoal, to);
      case OpenDay():
        break;
    }
  }

  Future<Task?> _task(String id) =>
      (db.select(db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();
}
