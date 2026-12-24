/// What the page links do in the browser: move the menu, focus Talk, open a
/// sheet or start a file photo. Nothing here touches the phone's hardware.
library;

import 'dart:async';

import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/food/meal_sheet.dart';
import '../ui/habits/habit_sheet.dart';
import '../ui/money/add_money_sheet.dart';
import '../ui/money/transaction_sheet.dart';
import '../ui/money/wish_sheet.dart';
import '../ui/photo/photo_ports.dart';
import '../ui/today/task_sheet.dart';
import '../ui/today/today_toast.dart';
import 'online_blind_sheet.dart';
import 'photo_windows.dart';
import 'web_photo_picker.dart';

class WebActions {
  WebActions({
    required this.context,
    required this.ref,
    required this.openPage,
    required this.openSettings,
    required this.openTalk,
    this.hosted = false,
  });

  final BuildContext context;
  final WidgetRef ref;
  final ValueChanged<String> openPage;
  final ValueChanged<String> openSettings;
  final VoidCallback openTalk;

  /// True on Aurora online: the AI key and photos stay on the phone.
  final bool hosted;

  AuroraDatabase get _db => ref.read(databaseProvider);
  AppClock get _clock => ref.read(appClockProvider);

  BrowserPhotoPicker get _picker {
    final PhotoPicker picker = ref.read(photoPickerProvider);
    return picker is BrowserPhotoPicker
        ? picker
        : BrowserPhotoPicker(choose: () => picker.chooseFromGallery());
  }

  void toast(String message, {String? actionLabel, VoidCallback? onAction}) {
    if (!context.mounted) return;
    showTodayToast(
      context,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      bottomPadding: 28,
    );
  }

  void go(String page) => openPage(page);

  void settings(String pane) => openSettings(pane);

  /// "Add a photo" in Talk: choose a file, then read it in a window.
  Future<void> addPhoto() async {
    if (hosted) {
      await showOnlineBlindSheet(
        context,
        from: OnlineBlindFrom.food,
        onOther: openTalk,
      );
      return;
    }
    final BrowserPhotoPicker picker = _picker;
    final PickedPhoto? photo = await picker.choose();
    if (photo == null || !context.mounted) return;
    picker.queue(photo);
    await showFoodPhotoWindow(
      context,
      onClose: () {},
      onAdded: () => go('food'),
      onOpenKeys: () => settings('keys'),
      onOpenTalk: openTalk,
    );
  }

  /// The receipt scanner from Money: choose a file, then read it in a window.
  Future<void> scanReceipt() async {
    if (hosted) {
      await showOnlineBlindSheet(
        context,
        from: OnlineBlindFrom.money,
        onOther: () {
          if (context.mounted) unawaited(showAddMoneySheet(context));
        },
      );
      return;
    }
    final BrowserPhotoPicker picker = _picker;
    final PickedPhoto? photo = await picker.choose();
    if (photo == null || !context.mounted) return;
    await showReceiptPhotoWindow(
      context,
      photo: PickedPhotoBytes(photo.bytes),
      onOpenKeys: () => settings('keys'),
    );
  }

  Future<void> syncCalendarsNow() async {
    toast('This is set on your phone.');
  }

  Future<void> accept(Suggestion suggestion) async {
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
          onAction: () async {
            final UndoResult undo = await history.undoAction(action);
            if (!context.mounted) return;
            if (undo is! UndoApplied) {
              toast("Couldn't undo that: something changed since.");
            }
          },
        );
      case CheckInUnchanged(:final reason):
        toast(reason);
      case CheckInNotOpen():
        toast('That suggestion was already answered.');
      case CheckInMissing():
        toast("That suggestion isn't there any more.");
    }
  }

  Future<void> editCard(CardEntry card) async {
    final String? id = card.targetId;
    if (id == null) {
      toast('Nothing to edit there.');
      return;
    }
    switch (card.kind) {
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
        settings('mem');
      case CardKind.category:
        toast('You can change categories in any task.');
      case CardKind.wish:
        await showWishSheet(context, id);
    }
  }
}
