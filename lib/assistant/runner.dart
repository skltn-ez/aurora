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
  const RunFailed(this.reason, {this.verbatim = false});

  final String reason;

  /// True when [reason] is already a full sentence for the user.
  final bool verbatim;
}

/// Thrown inside a write to refuse it. Rolls the write back.
class WriteRefused implements Exception {
  const WriteRefused(this.reason, {this.verbatim = false});

  final String reason;
  final bool verbatim;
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
    required this.wishes,
    required this.memory,
    required this.groups,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final HistoryRepository history;
  final TaskRepository tasks;
  final HabitRepository habits;
  final FoodRepository food;
  final MoneyRepository money;
  final WishRepository wishes;
  final MemoryRepository memory;
  final GroupRepository groups;

  late final TimerRepository timers = TimerRepository(db, ctx);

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
      return RunFailed(e.reason, verbatim: e.verbatim);
    } catch (_) {
      return const RunFailed('it could not be saved');
    }
  }

  Future<String?> _apply(AssistantAction a) async {
    switch (a) {
      case AddTaskAction():
        // A group that does not exist yet has a name and no id: it is made
        // first, in the same undoable step. A deleted one is not made again.
        final named = a.groupId == null ? a.groupName?.trim() ?? '' : '';
        final t = await _createTask(
          a,
          groupId: named.isEmpty ? null : (await _groupNamed(named)).id,
        );
        return t.id;
      case StartTimerAction():
        try {
          final t = await timers.start(
            length: Duration(seconds: a.seconds),
            name: a.name,
            from: a.fromUtc,
            who: _who,
          );
          return t.id;
        } on TimerLimit catch (e) {
          throw WriteRefused(e.message, verbatim: true);
        }
      case ChangeTimerAction():
        try {
          final CountdownTimer? changed = switch (a.kind) {
            'cancel' => await timers.cancel(a.timerId, who: _who),
            'pause' => await timers.pause(a.timerId, who: _who),
            'resume' => await timers.resume(a.timerId, who: _who),
            'addTime' => await timers.addTime(
              a.timerId,
              Duration(seconds: a.seconds),
              who: _who,
            ),
            _ => null,
          };
          if (changed == null) {
            throw const WriteRefused('that timer is no longer going');
          }
          return a.timerId;
        } on TimerLimit catch (e) {
          throw WriteRefused(e.message, verbatim: true);
        }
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
          note: a.note,
          atMost: a.atMost,
          who: _who,
        );
        return h.id;
      case ChangeHabitAction():
        // Only the fields the action sets change; the rest of the row, its
        // steps, reminder and entries are written back as they are.
        final Habit? habit = await (db.select(
          db.habits,
        )..where((h) => h.id.equals(a.habitId))).getSingleOrNull();
        if (habit == null) throw const WriteRefused('that habit is gone');
        await habits.updateHabit(
          habit.copyWith(
            note: a.note ?? habit.note,
            goal: Value<int?>(a.goal ?? habit.goal),
            atMost: a.atMost ?? habit.atMost,
          ),
          who: _who,
        );
        return habit.id;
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
        final group = a.groupName?.trim();
        final movesGroup = group != null && group.isNotEmpty;
        // A group on its own is one write: only the move, so the change log
        // keeps a single row for it.
        final onlyGroup =
            movesGroup &&
            a.newTitle == null &&
            a.day == null &&
            time == null &&
            a.leadMinutes == null;
        if (!onlyGroup) {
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
        }
        // A group named by words is created only when it does not exist yet,
        // in the same undoable step as the move.
        if (movesGroup) {
          final target = await _groupNamed(group);
          await tasks.setGroup(a.taskId, target.id, who: _who);
        }
        return a.taskId;
      case CreateGroupAction():
        return (await _groupNamed(a.name)).id;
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
      case AddWishAction():
        final wish = await wishes.addWish(
          name: a.name,
          priceMinor: a.priceMinor,
          plan: a.plan,
          targetMonth: a.targetMonth,
          monthlyMinor: a.monthlyMinor,
          who: _who,
        );
        return wish.id;
      case WishMoneyAction():
        final wish = await wishes.wishById(a.wishId);
        if (wish == null) {
          throw const WriteRefused('that wish is no longer there');
        }
        if (a.back) {
          await wishes.takeBack(a.wishId, a.amountMinor, who: _who);
        } else {
          await wishes.setAside(a.wishId, a.amountMinor, who: _who);
        }
        return a.wishId;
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

  Future<Task> _createTask(AddTaskAction a, {String? groupId}) async {
    final String? group = groupId ?? a.groupId;
    try {
      return await tasks.createTask(
        title: a.title,
        day: a.day,
        timeMinutes: a.timeMinutes,
        reminderLeadMinutes: a.leadMinutes,
        repeat: a.repeat,
        groupId: group,
        who: _who,
      );
    } on ArgumentError {
      // The group may have been deleted while the card/question was waiting.
      if (group == null) rethrow;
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

  /// The group called [name], made with the first unused colour when there is
  /// none yet. Names match case-insensitively, as the group sheet's do.
  Future<TaskGroup> _groupNamed(String name) async {
    if (name.isEmpty) {
      throw const WriteRefused('a category needs a name');
    }
    if (name.length > kGroupNameMax) {
      throw WriteRefused(
        'a category name can be at most $kGroupNameMax letters',
      );
    }
    final known = await groups.findByName(name);
    if (known != null) return known;
    try {
      return await groups.createGroup(
        name: name,
        color: await groups.nextColor(),
        who: _who,
      );
    } on GroupNameProblem {
      // Another card may have made it a moment ago, or the name is not one
      // the group sheet would take.
      final raced = await groups.findByName(name);
      if (raced != null) return raced;
      throw const WriteRefused('that name cannot be used for a category');
    }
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
