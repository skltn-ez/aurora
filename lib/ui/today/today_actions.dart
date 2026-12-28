/// Actions shared by the Today page cards: opening items, ticking tasks
/// (with the pay-the-bill rule), and accepting or dismissing suggestions.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/checkins/checkin_action.dart';
import 'agenda_data.dart';
import 'change_sheet.dart';
import 'event_sheet.dart';
import 'plan_sheet.dart';
import 'task_sheet.dart';
import 'today_format.dart';
import 'today_toast.dart';

/// Opens the sheet for an agenda item: the event sheet for events, the
/// task sheet for tasks.
void openAgendaItem(BuildContext context, AgendaItem item) {
  if (item.isEvent) {
    if (item.eventId != null) showEventSheet(context, item.eventId!);
  } else if (item.taskId != null) {
    showTaskSheet(context, taskId: item.taskId, day: item.day);
  }
}

/// The first open bill linked to [taskId], if any. Reads the list that both
/// Today and "What's next" keep loaded for their rows.
Bill? openBillForTask(WidgetRef ref, String taskId) {
  for (final Bill b in ref.read(allBillsProvider).value ?? const <Bill>[]) {
    if (b.taskId == taskId && !b.settled) return b;
  }
  return null;
}

/// Marks one occurrence done or not done. Ticking a task that pays an open
/// bill pays the bill instead, like the design's finish rule.
Future<void> toggleTaskOccurrence(
  BuildContext context,
  WidgetRef ref,
  TaskOccurrence occurrence,
) async {
  final bool done = !occurrence.done;
  final Bill? bill = done ? openBillForTask(ref, occurrence.task.id) : null;
  final HistoryRepository history = ref.read(historyRepositoryProvider);
  try {
    final UndoableAction action = await history.runUndoable(() async {
      if (bill != null) {
        await ref.read(moneyRepositoryProvider).payBill(bill.id);
      } else {
        await ref
            .read(taskRepositoryProvider)
            .setDone(occurrence.task.id, occurrence.day, done);
      }
    });
    if (context.mounted) {
      showTodayToast(
        context,
        message: bill != null
            ? '${bill.title} bill paid, '
                  '${moneyText(bill.amountMinor, currency: ref.read(currencyProvider))}'
            : done
            ? '${occurrence.task.title} is done'
            : '${occurrence.task.title} is back on your list',
        actionLabel: 'Undo',
        onAction: todayUndoAction(context, history, action),
        bottomPadding: 98,
      );
    }
  } catch (_) {
    if (context.mounted) {
      showTodayToast(
        context,
        message: 'Could not update that task',
        bottomPadding: 98,
      );
    }
  }
}

/// The banner action. Suggestions with plan rows open the plan sheet; a
/// check-in action opens the change sheet, where View only shows the change
/// and nothing happens until its button is pressed. An open-day action just
/// goes to [onOpenAgenda], since it changes no data. Anything else goes to
/// [onAccept] when the page provides one, and is accepted straight away
/// otherwise.
void acceptSuggestion(
  BuildContext context,
  WidgetRef ref,
  Suggestion suggestion,
  Map<String, Object?>? payload, {
  void Function(Suggestion suggestion)? onAccept,
  VoidCallback? onOpenAgenda,
}) {
  if (payload != null && payload['rows'] is List) {
    showPlanSheet(context, suggestion);
    return;
  }
  final CheckInAction? action = checkInActionOf(payload);
  if (action is OpenDay) {
    onOpenAgenda?.call();
    return;
  }
  if (action != null && onAccept != null) {
    showChangeSheet(
      context,
      suggestion,
      action,
      onAccept: () => onAccept(suggestion),
    );
    return;
  }
  if (onAccept != null) {
    onAccept(suggestion);
    return;
  }
  final HistoryRepository history = ref.read(historyRepositoryProvider);
  history
      .runUndoable(
        () => ref
            .read(suggestionRepositoryProvider)
            .decide(suggestion.id, 'accepted', who: 'user'),
      )
      .then((UndoableAction action) {
        if (context.mounted) {
          showTodayToast(
            context,
            message: '${suggestion.title} done',
            actionLabel: 'Undo',
            onAction: todayUndoAction(context, history, action),
            bottomPadding: 98,
          );
        }
      });
}

/// Dismisses an open suggestion.
void dismissSuggestion(WidgetRef ref, Suggestion suggestion) {
  ref
      .read(suggestionRepositoryProvider)
      .decide(suggestion.id, 'dismissed', who: 'user');
}

/// The first open suggestion whose settings toggle allows it.
Suggestion? firstEnabledSuggestion(
  List<Suggestion> suggestions,
  Map<String, Setting> settings,
) {
  for (final Suggestion s in suggestions) {
    if (suggestionEnabled(s, settings)) return s;
  }
  return null;
}
