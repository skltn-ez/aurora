/// Toasts with Undo for the habit screens.
///
/// Every undoable write goes through [HistoryRepository.runUndoable], which
/// returns exactly the change rows that write made — even while change
/// tracking is switched off, because the rows are still recorded, just
/// hidden. The toast keeps that [UndoableAction] and passes it to
/// [HistoryRepository.undoAction] on Undo, so it can never revert a change
/// something else made in between.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'habit_view.dart';

/// The line shown when a log takes a limit habit over its goal, with the
/// habit's "Why or how" note in quotes on a second line when there is one.
String habitOverLimitMessage(HabitVm vm, int amount) {
  final String first =
      "That's $amount ${vm.unit} today. You wanted at most ${vm.goal}.";
  final String? note = vm.note;
  return note == null ? first : '$first\n"$note"';
}

/// Runs [write] as one undoable change, then shows [message] with Undo once
/// [after] runs (usually popping the sheet, so the toast is not hidden
/// behind it). A failed write shows [failureMessage] and changes nothing
/// (each repository method is one transaction). Take [messenger] before the
/// first await.
Future<UndoableAction?> trackedHabitWrite({
  required ScaffoldMessengerState messenger,
  required HistoryRepository history,
  required Future<void> Function() write,
  required String message,
  String failureMessage = "Couldn't save that. Try again.",
  Future<void> Function()? after,
  bool laptop = false,
}) async {
  try {
    final UndoableAction action = await history.runUndoable(write);
    if (after != null) await after();
    showHabitToast(
      messenger,
      message,
      undoLabel: action.isEmpty ? null : 'Undo',
      onUndo: action.isEmpty
          ? null
          : habitUndoAction(messenger, history, action, laptop: laptop),
      laptop: laptop,
    );
    return action;
  } catch (_) {
    showHabitToast(messenger, failureMessage, laptop: laptop);
    return null;
  }
}

/// The Undo callback for a toast: undoes exactly [action] and reports a
/// refusal. [history] and [action] must be captured before the sheet that
/// made them closes.
VoidCallback habitUndoAction(
  ScaffoldMessengerState messenger,
  HistoryRepository history,
  UndoableAction action, {
  bool laptop = false,
}) => () {
  history
      .undoAction(action)
      .then((UndoResult result) {
        if (result is UndoApplied) return;
        showHabitToast(messenger, _undoRefusal(result), laptop: laptop);
      })
      .catchError((Object _) {
        showHabitToast(
          messenger,
          "Couldn't undo that. Try again.",
          laptop: laptop,
        );
      });
};

String _undoRefusal(UndoResult result) => switch (result) {
  UndoAlreadyDone() => 'That change was already undone.',
  UndoConflict(:final reason) =>
    "Can't undo: $reason. Check the change history.",
  UndoNotFound() => "Can't undo: that change is no longer there.",
  UndoApplied() => '',
};

/// Shows a pill toast over the page. Pass [messenger] taken before any await,
/// so the toast still shows after a sheet has closed.
void showHabitToast(
  ScaffoldMessengerState messenger,
  String message, {
  String? undoLabel,
  VoidCallback? onUndo,
  double bottomPadding = 28,
  bool laptop = false,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: const Color(0x00000000),
        padding: EdgeInsets.zero,
        margin: laptop
            ? const EdgeInsets.fromLTRB(0, 0, 0, 24)
            : EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
        duration: const Duration(seconds: 5),
        content: AuroraToast(
          message: message,
          semanticLabel: message,
          actionLabel: undoLabel,
          onAction: onUndo == null
              ? null
              : () {
                  messenger.hideCurrentSnackBar();
                  onUndo();
                },
        ),
      ),
    );
}
