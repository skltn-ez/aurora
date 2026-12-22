/// Opens the task, habit or event a reminder notification was tapped for.
/// A target that was deleted since the reminder rang shows a toast.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/shell/shell_actions.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/habits/habit_sheet.dart';
import 'package:aurora/ui/today/event_sheet.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens what [payload] points at, on Today.
Future<void> openReminder(
  BuildContext context,
  WidgetRef ref,
  ReminderPayload payload,
) async {
  final ShellActions a = ShellActions(context, ref);
  final AuroraDatabase db = ref.read(databaseProvider);
  final String id = payload.refId;
  switch (payload.kind) {
    case ReminderKind.task:
      final Task? task = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (!context.mounted) return;
      if (task == null) {
        a.toast('That task no longer exists.');
        return;
      }
      a.selectTab(ShellTabIndex.today);
      await showTaskSheet(context, taskId: id);
    case ReminderKind.habit:
      final Habit? habit = await (db.select(
        db.habits,
      )..where((h) => h.id.equals(id))).getSingleOrNull();
      if (!context.mounted) return;
      if (habit == null) {
        a.toast('That habit no longer exists.');
        return;
      }
      a.selectTab(ShellTabIndex.today);
      await showHabitSheet(context, id);
    case ReminderKind.event:
      final CalendarEvent? event = await (db.select(
        db.calendarEvents,
      )..where((e) => e.id.equals(id))).getSingleOrNull();
      if (!context.mounted) return;
      if (event == null) {
        a.toast('That event no longer exists.');
        return;
      }
      a.selectTab(ShellTabIndex.today);
      await showEventSheet(context, id);
  }
}
