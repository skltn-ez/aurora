/// Toasts with Undo for Money and Food.
///
/// Every write goes through [HistoryRepository.runUndoable], which returns
/// exactly the change rows that write made — even while change tracking is
/// switched off, because the rows are still recorded, just hidden. The toast
/// keeps that [UndoableAction] and passes it to [HistoryRepository.undoAction]
/// on Undo, so it can never revert a change something else made in between.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';

/// Runs [write] as one undoable change, then shows [message] with Undo.
///
/// Returns the [UndoableAction] on success, or null when the write failed —
/// a failure toast is shown instead and each repository method is one
/// transaction, so nothing is left half done. Take [messenger] before the
/// first await.
Future<UndoableAction?> trackedWrite({
  required ScaffoldMessengerState messenger,
  required HistoryRepository history,
  required Future<void> Function() write,
  required String message,
  String failureMessage = "Couldn't save that. Try again.",
  bool laptop = false,
}) async {
  try {
    final UndoableAction action = await history.runUndoable(write);
    showMoneyToast(
      messenger,
      message,
      undoLabel: action.isEmpty ? null : 'Undo',
      onUndo: action.isEmpty
          ? null
          : undoAction(messenger, history, action, laptop: laptop),
      laptop: laptop,
    );
    return action;
  } catch (_) {
    showMoneyToast(messenger, failureMessage, laptop: laptop);
    return null;
  }
}

/// The Undo callback for a toast: undoes exactly [action] and reports a
/// refusal. [history] and [action] must be captured before the sheet that
/// made them closes.
VoidCallback undoAction(
  ScaffoldMessengerState messenger,
  HistoryRepository history,
  UndoableAction action, {
  bool laptop = false,
}) => () {
  history
      .undoAction(action)
      .then((UndoResult result) {
        if (result is UndoApplied) return;
        showMoneyToast(messenger, _undoRefusal(result), laptop: laptop);
      })
      .catchError((Object _) {
        showMoneyToast(
          messenger,
          "Couldn't undo that. Try again.",
          laptop: laptop,
        );
      });
};

/// Undoes one change-log row directly — the Insights history list works on
/// single rows. Returns a short message when Undo could not be applied, or
/// null when it worked.
Future<String?> undoChange(HistoryRepository history, String changeId) async {
  final UndoResult result = await history.undo(changeId);
  if (result is UndoApplied) return null;
  return _undoRefusal(result);
}

String _undoRefusal(UndoResult result) => switch (result) {
  UndoAlreadyDone() => 'That change was already undone.',
  UndoConflict(:final reason) =>
    "Can't undo: $reason. Check the change history.",
  UndoNotFound() => "Can't undo: that change is no longer there.",
  UndoApplied() => '',
};

/// Shows a pill toast over the page. Pass [messenger] taken before any await,
/// so the toast still shows after a sheet has closed.
void showMoneyToast(
  ScaffoldMessengerState messenger,
  String message, {
  String? undoLabel,
  VoidCallback? onUndo,
  bool laptop = false,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: Colors.transparent,
        padding: EdgeInsets.zero,
        margin: laptop
            ? const EdgeInsets.fromLTRB(0, 0, 0, 24)
            : const EdgeInsets.fromLTRB(16, 0, 16, 112),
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
