/// Every callback a page gets from the shell goes through here, so each one
/// leads somewhere real: a route, another tab, a sheet, the database, or a
/// toast when the target no longer exists.
library;

import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/food/meal_sheet.dart';
import 'package:aurora/ui/habits/habit_sheet.dart';
import 'package:aurora/ui/money/add_money_sheet.dart';
import 'package:aurora/ui/money/transaction_sheet.dart';
import 'package:aurora/ui/money/wish_sheet.dart';
import 'package:aurora/ui/photo/no_photo_reader_sheet.dart';
import 'package:aurora/ui/photo/photo_reader_provider.dart';
import 'package:aurora/ui/photo/receipt_sheet.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:aurora/ui/today/today_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The shell's actions for one build of a page. Use it only while [context]
/// is mounted; read values before any await.
class ShellActions {
  ShellActions(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  AuroraDatabase get _db => ref.read(databaseProvider);
  AppClock get _clock => ref.read(appClockProvider);

  void selectTab(int index) =>
      ref.read(shellTabProvider.notifier).select(index);

  void openTalk() => context.push('/talk');

  Future<void> openPhoto() => openPhotoEntry(
    context,
    ref,
    from: NoPhotoReaderFrom.food,
    proceed: () => context.push('/photo'),
    onAddKey: () => openSettings(pane: 'keys'),
    onOther: () {
      // From Talk, "Say what you ate" just closes the sheet: the composer is
      // already there. From a tab it opens Talk.
      if (GoRouterState.of(context).uri.path != '/talk') openTalk();
    },
  );

  void openAgenda() => context.push('/agenda');

  void openHabits() => context.push('/habits');

  void openAnalytics() => context.push('/analytics');

  void openWishlist() => context.push('/money/wishlist');

  void openSettings({String? pane}) =>
      context.push(pane == null ? '/settings' : '/settings?pane=$pane');

  /// Takes the top route off. Nothing happens on the root tabs.
  void back() {
    if (context.canPop()) context.pop();
  }

  /// Shows a toast. Tab pages keep it clear of the dock.
  void toast(String message, {String? actionLabel, VoidCallback? onAction}) {
    if (!context.mounted) return;
    showTodayToast(
      context,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      bottomPadding: _onTabs ? 98 : 28,
    );
  }

  bool get _onTabs => GoRouterState.of(context).uri.path == '/';

  /// "Sync now" on the agenda: syncs the connected calendars, or says none is.
  Future<void> syncCalendarsNow() async {
    final bool ok = await ref.read(calendarsPortProvider).syncNow();
    toast(
      ok
          ? 'Calendars synced.'
          : "Calendars didn't sync. Connect one in Settings first.",
    );
  }

  /// The receipt scanner, with its key shortcut to Settings.
  Future<void> scanReceipt() => openPhotoEntry(
    context,
    ref,
    from: NoPhotoReaderFrom.money,
    proceed: () =>
        showReceiptSheet(context, onOpenKeys: () => openSettings(pane: 'keys')),
    onAddKey: () => openSettings(pane: 'keys'),
    onOther: () => showAddMoneySheet(context),
  );

  /// "Yes" on a suggestion: applies it through the check-in rules, with Undo.
  Future<void> acceptSuggestion(Suggestion suggestion) async {
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final CheckInAccept result = await CheckIns(
      db: _db,
      ctx: _clock,
    ).accept(suggestion.id);
    if (!context.mounted) return;
    switch (result) {
      case CheckInAccepted(:final action):
        toast(
          'Added.',
          actionLabel: 'Undo',
          onAction: () => _undo(history, action),
        );
      case CheckInUnchanged(:final reason):
        toast(reason);
      case CheckInNotOpen():
        toast('That suggestion was already answered.');
      case CheckInMissing():
        toast("That suggestion isn't there any more.");
    }
  }

  Future<void> _undo(HistoryRepository history, UndoableAction action) async {
    final UndoResult result = await history.undoAction(action);
    if (!context.mounted) return;
    if (result is! UndoApplied) {
      toast("Couldn't undo that: something changed since.");
    }
  }

  /// "Edit" on a card: opens what the card points at, or says it is gone.
  Future<void> editCard(CardEntry card) async {
    final String? id = card.targetId;
    if (id == null) {
      toast('Nothing to edit there.');
      return;
    }
    switch (card.kind) {
      // Every change card is about a task: ticked, moved, renamed or deleted.
      case CardKind.task || CardKind.change:
        final Task? task = await (_db.select(
          _db.tasks,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (task == null) {
          toast('That task no longer exists.');
        } else if (context.mounted) {
          await showTaskSheet(context, taskId: id);
        }
      case CardKind.habit:
        final Habit? habit = await (_db.select(
          _db.habits,
        )..where((h) => h.id.equals(id))).getSingleOrNull();
        if (habit == null) {
          toast('That habit no longer exists.');
        } else if (context.mounted) {
          await showHabitSheet(context, id);
        }
      case CardKind.meal:
        final Meal? meal = await (_db.select(
          _db.meals,
        )..where((m) => m.id.equals(id))).getSingleOrNull();
        if (meal == null) {
          toast('That meal no longer exists.');
        } else if (context.mounted) {
          await showMealSheet(context, id);
        }
      case CardKind.money:
        final MoneyTransaction? tx = await (_db.select(
          _db.transactions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (tx == null) {
          toast('That transaction no longer exists.');
        } else if (context.mounted) {
          await showTransactionSheet(context, tx);
        }
      case CardKind.memory:
        openSettings(pane: 'mem');
      case CardKind.category:
        toast('You can change categories in any task.');
      case CardKind.wish:
        await showWishSheet(context, id);
    }
  }
}
