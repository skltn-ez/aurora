/// Runs one action as a single undoable change, with who = 'aurora'.
///
/// Every write goes through the repositories inside
/// [HistoryRepository.runUndoable]. A refusal throws inside that transaction,
/// so nothing it wrote is kept.
library;

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

const String _who = 'aurora';

sealed class RunResult {
  const RunResult();
}

final class RunDone extends RunResult {
  const RunDone(this.handle, this.targetId);

  /// The change-log rows this run wrote. Empty when nothing changed.
  final UndoableAction handle;
  final String? targetId;
}

/// Nothing was written. [reason] is a plain sentence.
final class RunFailed extends RunResult {
  const RunFailed(this.reason);

  final String reason;
}

/// Thrown inside a write to refuse it. Rolls the write back.
class WriteRefused implements Exception {
  const WriteRefused(this.reason);

  final String reason;
}

class ActionRunner {
  ActionRunner({
    required this.db,
    required this.ctx,
    required this.history,
    required this.tasks,
    required this.habits,
    required this.food,
    required this.money,
    required this.memory,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final HistoryRepository history;
  final TaskRepository tasks;
  final HabitRepository habits;
  final FoodRepository food;
  final MoneyRepository money;
  final MemoryRepository memory;

  /// [inSameWrite] runs in the same transaction, after the action, and gets
  /// the id of the row the action touched. If it throws, the action is undone.
  Future<RunResult> run(
    AssistantAction action, {
    Future<void> Function(String? targetId)? inSameWrite,
  }) => write(() async {
    final target = await _apply(action);
    await inSameWrite?.call(target);
    return target;
  });

  /// Run [body] as one undoable change. [body] returns the id of the row it
  /// touched, for Edit. Any [WriteRefused] or other failure writes nothing.
  Future<RunResult> write(Future<String?> Function() body) async {
    String? target;
    try {
      final handle = await history.runUndoable(() async {
        target = await body();
      });
      return RunDone(handle, target);
    } on WriteRefused catch (e) {
      return RunFailed(e.reason);
    } catch (_) {
      return const RunFailed('it could not be saved');
    }
  }

  Future<String?> _apply(AssistantAction a) async {
    switch (a) {
      case AddTaskAction():
        final t = await _createTask(a);
        return t.id;
      case AddHabitAction():
        final h = await habits.createHabit(
          name: a.name,
          kind: a.kind,
          goal: a.goal,
          unit: a.unit.isEmpty ? null : a.unit,
          weekdays: a.weekdays.toSet(),
          reminderMinutes: a.reminderMinutes,
          reminderEveryMinutes: a.everyMinutes,
          reminderUntilMinutes: a.untilMinutes,
          who: _who,
        );
        return h.id;
      case LogHabitAction():
        final habit = await (db.select(
          db.habits,
        )..where((h) => h.id.equals(a.habitId))).getSingleOrNull();
        if (habit == null) throw const WriteRefused('that habit is gone');
        final today = ctx.today();
        switch (habit.kind) {
          case 'count':
            await habits.adjustCount(habit.id, today, a.amount, who: _who);
          case 'check':
            await habits.setEntry(
              habitId: habit.id,
              day: today,
              value: 1,
              who: _who,
            );
          default:
            throw const WriteRefused(
              'steps are ticked off on the Habits screen',
            );
        }
        return habit.id;
      case CompleteTaskAction():
        await _requireTask(a.taskId);
        await tasks.setDone(a.taskId, a.day, true, who: _who);
        return a.taskId;
      case ChangeTaskAction():
        final t = await _requireTask(a.taskId);
        final time = a.timeMinutes;
        await tasks.updateTask(
          t.copyWith(
            title: a.newTitle ?? t.title,
            day: a.day ?? t.day,
            timeMinutes: time == null
                ? const Value.absent()
                : Value<int?>(time),
            timeZone: time == null || t.timeZone != null
                ? const Value.absent()
                : Value<String?>(ctx.zoneName),
            reminderLeadMinutes: a.leadMinutes ?? t.reminderLeadMinutes,
          ),
          who: _who,
        );
        return a.taskId;
      case DeleteTaskAction():
        await _requireTask(a.taskId);
        await tasks.deleteTask(a.taskId, who: _who);
        return a.taskId;
      case DeleteLastTaskAction():
        await _requireTask(a.taskId);
        await tasks.deleteTask(a.taskId, who: _who);
        return a.taskId;
      case AddMealAction():
        final meal = await food.createMeal(
          day: ctx.today(),
          mealType: a.mealType,
          items: [
            for (final l in a.lines)
              MealItemDraft(
                name: l.name,
                kcal: l.kcal,
                proteinG: l.protein,
                carbsG: l.carbs,
                fatG: l.fat,
              ),
          ],
          who: _who,
        );
        return meal.id;
      case AddSpendingAction():
        final tx = await money.addTransaction(
          day: a.day,
          kind: a.income ? 'income' : 'expense',
          amountMinor: a.amountMinor,
          categoryId: a.categoryId,
          note: a.note,
          who: _who,
        );
        return tx.id;
      case RememberAction():
        return _memoryId(
          await memory.add(text: a.text, topic: a.topic, who: _who),
        );
      case ForgetAction():
        final gone = await memory.delete(a.factId, who: _who);
        if (!gone) throw const WriteRefused('it is no longer in memory');
        return a.factId;
      case PatternAction():
        return _memoryId(await memory.accept(a.proposalId, who: _who));
    }
  }

  Future<Task> _createTask(AddTaskAction a) async {
    try {
      return await tasks.createTask(
        title: a.title,
        day: a.day,
        timeMinutes: a.timeMinutes,
        reminderLeadMinutes: a.leadMinutes,
        repeat: a.repeat,
        groupId: a.groupId,
        who: _who,
      );
    } on ArgumentError {
      // The group may have been deleted while the card/question was waiting.
      if (a.groupId == null) rethrow;
      return await tasks.createTask(
        title: a.title,
        day: a.day,
        timeMinutes: a.timeMinutes,
        reminderLeadMinutes: a.leadMinutes,
        repeat: a.repeat,
        who: _who,
      );
    }
  }

  Future<Task> _requireTask(String id) async {
    final t = await (db.select(
      db.tasks,
    )..where((x) => x.id.equals(id))).getSingleOrNull();
    if (t == null) throw const WriteRefused('that task is no longer there');
    return t;
  }

  String? _memoryId(MemoryResult r) => switch (r) {
    MemorySaved(:final fact) => fact.id,
    MemoryAlreadyKnown() => throw const WriteRefused('I already know that'),
    MemoryOff() => throw const WriteRefused(
      'memory is off; turn it on in Settings, under Memory',
    ),
    MemorySecret() => throw const WriteRefused(
      "I don't keep passwords, PINs, card numbers or keys in memory",
    ),
    MemoryInvalid(:final reason) => throw WriteRefused(
      reason == 'too long'
          ? 'that is longer than $kMemoryLimit characters'
          : 'that text cannot be saved',
    ),
    _ => throw const WriteRefused('that did not save'),
  };
}

const int kMemoryLimit = MemoryRepository.maxTextLength;
