/// A readable answer list in the Talk conversation: a heading, one row per
/// thing, a tick for tasks and check habits, and live state from the database.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../assistant/assistant.dart';
import '../../data/data.dart';
import '../money/money_providers.dart';
import '../shared/shared.dart';
import '../today/today_toast.dart';
import 'talk_money.dart';

final _tasksDayProvider = StreamProvider.family<List<TaskOccurrence>, String>(
  (ref, day) => ref.watch(taskRepositoryProvider).watchDay(day),
);

final _eventsDayProvider = StreamProvider.family<List<CalendarEvent>, String>(
  (ref, day) => ref.watch(calendarRepositoryProvider).watchRange(day, day),
);

final _habitsDueProvider = StreamProvider.family<List<Habit>, String>(
  (ref, day) => ref.watch(habitRepositoryProvider).watchDueOn(day),
);

final _habitEntriesProvider = StreamProvider.family<List<HabitEntry>, String>(
  (ref, day) => ref.watch(habitRepositoryProvider).watchEntriesOn(day),
);

final _mealsDayProvider = StreamProvider.family<List<MealBundle>, String>(
  (ref, day) => ref.watch(foodRepositoryProvider).watchMealsOn(day),
);

final _transactionsProvider = StreamProvider<List<MoneyTransaction>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchTransactions(),
);

class TalkListCard extends ConsumerStatefulWidget {
  const TalkListCard({super.key, required this.entry, this.onOpen});

  final TextEntry entry;

  /// Opens the task sheet, event sheet, habit sheet, Food page or Money page.
  final void Function(TalkListRow row)? onOpen;

  @override
  ConsumerState<TalkListCard> createState() => _TalkListCardState();
}

class _TalkListCardState extends ConsumerState<TalkListCard> {
  static const double _width = 300;
  static const int _firstRows = 8;

  bool _expanded = false;

  TalkList get _list => widget.entry.list!;

  Future<void> _toggleTask(TaskOccurrence occurrence) async {
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final TaskRepository tasks = ref.read(taskRepositoryProvider);
    final bool done = !occurrence.done;
    try {
      final UndoableAction action = await history.runUndoable(
        () => tasks.setDone(occurrence.task.id, occurrence.day, done),
      );
      if (!mounted) return;
      showTodayToast(
        context,
        message: done
            ? '${occurrence.task.title} is done'
            : '${occurrence.task.title} is back on your list',
        actionLabel: 'Undo',
        onAction: todayUndoAction(context, history, action),
        bottomPadding: 150,
      );
    } catch (_) {
      if (mounted) {
        showTodayToast(
          context,
          message: 'Could not update that task',
          bottomPadding: 150,
        );
      }
    }
  }

  Future<void> _toggleHabit(Habit habit, bool done) async {
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final HabitRepository habits = ref.read(habitRepositoryProvider);
    final bool next = !done;
    try {
      final UndoableAction action = await history.runUndoable(
        () => habits.setEntry(
          habitId: habit.id,
          day: _list.day,
          value: next ? 1 : 0,
        ),
      );
      if (!mounted) return;
      showTodayToast(
        context,
        message: next
            ? '${habit.name} is done'
            : '${habit.name} is back on your list',
        actionLabel: 'Undo',
        onAction: todayUndoAction(context, history, action),
        bottomPadding: 150,
      );
    } catch (_) {
      if (mounted) {
        showTodayToast(
          context,
          message: 'Could not update that habit',
          bottomPadding: 150,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TalkList list = _list;
    final String day = list.day;
    final String currency = ref.watch(currencyProvider);

    // Null until the first answer of a stream, so no row looks deleted while
    // it loads.

    final List<TaskOccurrence>? liveTasksNow =
        (list.kind == TalkListKind.tasks || list.kind == TalkListKind.day)
        ? ref.watch(_tasksDayProvider(day)).value
        : null;
    final Map<String, TaskOccurrence>? liveTasks = liveTasksNow == null
        ? null
        : <String, TaskOccurrence>{
            for (final TaskOccurrence o in liveTasksNow) o.task.id: o,
          };
    final List<CalendarEvent>? liveEventsNow =
        (list.kind == TalkListKind.events || list.kind == TalkListKind.day)
        ? ref.watch(_eventsDayProvider(day)).value
        : null;
    final Set<String>? liveEvents = liveEventsNow == null
        ? null
        : <String>{for (final CalendarEvent e in liveEventsNow) e.id};
    final List<Habit>? liveHabitsNow = list.kind == TalkListKind.habits
        ? ref.watch(_habitsDueProvider(day)).value
        : null;
    final Map<String, Habit>? liveHabits = liveHabitsNow == null
        ? null
        : <String, Habit>{for (final Habit h in liveHabitsNow) h.id: h};
    final List<HabitEntry>? liveEntriesNow = list.kind == TalkListKind.habits
        ? ref.watch(_habitEntriesProvider(day)).value
        : null;
    final Map<String, HabitEntry>? liveEntries = liveEntriesNow == null
        ? null
        : <String, HabitEntry>{
            for (final HabitEntry e in liveEntriesNow) e.habitId: e,
          };
    final List<MealBundle>? liveMealsNow = list.kind == TalkListKind.meals
        ? ref.watch(_mealsDayProvider(day)).value
        : null;
    final Set<String>? liveMeals = liveMealsNow == null
        ? null
        : <String>{for (final MealBundle m in liveMealsNow) m.meal.id};
    final List<MoneyTransaction>? liveTxNow = list.kind == TalkListKind.spending
        ? ref.watch(_transactionsProvider).value
        : null;
    final Set<String>? liveTx = liveTxNow == null
        ? null
        : <String>{for (final MoneyTransaction t in liveTxNow) t.id};

    final List<TalkListRow> rows = list.rows;
    final int hidden = rows.length - _firstRows;
    final List<TalkListRow> visible = _expanded || hidden <= 0
        ? rows
        : rows.take(_firstRows).toList();

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: _width,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(24),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              label: list.heading,
              excludeSemantics: true,
              child: TalkMoneyText(
                text: list.heading,
                style: theme.text.title18.copyWith(color: c.ink),
                currency: currency,
              ),
            ),
            const SizedBox(height: 6),
            for (final TalkListRow row in visible)
              _rowWidget(
                context,
                row,
                liveTasks: liveTasks,
                liveEvents: liveEvents,
                liveHabits: liveHabits,
                liveEntries: liveEntries,
                liveMeals: liveMeals,
                liveTx: liveTx,
              ),
            if (hidden > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: AuroraPressable(
                  onTap: () => setState(() => _expanded = !_expanded),
                  semanticLabel: _expanded
                      ? 'Show fewer rows'
                      : 'Show $hidden more',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          _expanded ? 'Show less' : 'Show $hidden more',
                          style: theme.text.link.copyWith(color: c.link),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rowWidget(
    BuildContext context,
    TalkListRow row, {
    required Map<String, TaskOccurrence>? liveTasks,
    required Set<String>? liveEvents,
    required Map<String, Habit>? liveHabits,
    required Map<String, HabitEntry>? liveEntries,
    required Set<String>? liveMeals,
    required Set<String>? liveTx,
  }) {
    final TaskOccurrence? task = row.type == TalkListRowType.task
        ? (liveTasks == null ? null : liveTasks[row.id])
        : null;
    final Habit? habit = row.type == TalkListRowType.habit
        ? (liveHabits == null ? null : liveHabits[row.id])
        : null;
    final bool deleted = switch (row.type) {
      TalkListRowType.task => liveTasks != null && task == null,
      TalkListRowType.event =>
        liveEvents != null && !liveEvents.contains(row.id),
      TalkListRowType.habit => liveHabits != null && habit == null,
      TalkListRowType.meal => liveMeals != null && !liveMeals.contains(row.id),
      TalkListRowType.expense => liveTx != null && !liveTx.contains(row.id),
      TalkListRowType.wish => false,
    };
    final bool done;
    if (row.type == TalkListRowType.task) {
      done = task?.done ?? row.done;
    } else if (row.type == TalkListRowType.habit) {
      done = liveEntries == null
          ? row.done
          : (liveEntries[row.id]?.value ?? 0) > 0;
    } else {
      done = row.done;
    }
    final int? minutes = row.type == TalkListRowType.task
        ? (task == null ? row.minutes : task.task.timeMinutes)
        : row.minutes;
    String? right = row.right;
    if (row.type == TalkListRowType.task) {
      right = minutes == null ? 'No time' : clockText(minutes);
    } else if (habit?.kind == 'count' && liveEntries != null) {
      right = '${liveEntries[row.id]?.value ?? 0} of ${habit!.goal ?? 0}';
    }
    final bool checkHabit =
        row.type == TalkListRowType.habit &&
        (habit?.kind ?? (row.right == null ? 'check' : '')) == 'check';
    final bool circle =
        !deleted && (row.type == TalkListRowType.task || checkHabit);

    final String label = <String>[
      row.title,
      if (right != null && right.isNotEmpty) right,
      if (circle) done ? 'done' : 'not done',
    ].join(', ');

    final Widget content = _RowBody(
      title: row.title,
      right: right,
      rightIsMoney:
          row.type == TalkListRowType.expense ||
          row.type == TalkListRowType.wish,
      done: done && row.type == TalkListRowType.task,
      struck: done && row.type == TalkListRowType.task,
    );

    Widget rowWidget = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (circle)
          AuroraPressable(
            onTap: () {
              if (row.type == TalkListRowType.task) {
                final TaskOccurrence? live = task;
                if (live != null) {
                  _toggleTask(live);
                }
              } else if (habit != null) {
                _toggleHabit(habit, done);
              }
            },
            semanticLabel: done
                ? 'Mark ${row.title} not done'
                : 'Mark ${row.title} done',
            toggled: done,
            child: SizedBox(
              width: 44,
              height: 48,
              child: Center(child: _TickCircle(done: done)),
            ),
          )
        else
          const SizedBox(width: 4),
        Expanded(
          child: AuroraPressable(
            onTap: deleted || widget.onOpen == null
                ? null
                : () => widget.onOpen!(row),
            semanticLabel: label,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: content,
              ),
            ),
          ),
        ),
      ],
    );
    if (deleted) {
      rowWidget = AnimatedOpacity(
        opacity: 0.45,
        duration: AuroraMotion.maybe(context, AuroraMotion.fade),
        child: rowWidget,
      );
    }
    return rowWidget;
  }
}

class _RowBody extends StatelessWidget {
  const _RowBody({
    required this.title,
    required this.right,
    required this.rightIsMoney,
    required this.done,
    required this.struck,
  });

  final String title;
  final String? right;
  final bool rightIsMoney;
  final bool done;
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double scale = MediaQuery.textScalerOf(context).scale(15);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool stacked = scale >= 22 || constraints.maxWidth < 180;
        final Widget titleWidget = Text(
          title,
          maxLines: stacked ? null : 2,
          overflow: stacked ? null : TextOverflow.ellipsis,
          style: theme.text.body16.copyWith(
            color: struck ? c.mute2 : c.ink,
            fontWeight: FontWeight.w500,
            decoration: struck
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        );
        final Widget? rightWidget = right == null || right!.isEmpty
            ? null
            : _RightChip(text: right!, money: rightIsMoney);
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              titleWidget,
              if (rightWidget != null) ...<Widget>[
                const SizedBox(height: 4),
                rightWidget,
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: titleWidget),
            if (rightWidget != null) ...<Widget>[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.52,
                ),
                child: rightWidget,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RightChip extends StatelessWidget {
  const _RightChip({required this.text, this.money = false});

  final String text;
  final bool money;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: money ? c.money : c.peach,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: theme.text.body15Medium.copyWith(
          color: money ? c.moneyInk : c.ink,
        ),
      ),
    );
  }
}

class _TickCircle extends StatelessWidget {
  const _TickCircle({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? c.actionBlue : null,
        border: Border.all(color: done ? c.actionBlue : c.boxEdge, width: 2),
      ),
      child: done ? Icon(Icons.check, size: 15, color: c.white) : null,
    );
  }
}
