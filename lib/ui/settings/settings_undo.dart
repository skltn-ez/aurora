/// Toasts with Undo for Settings, on top of
/// [HistoryRepository.runUndoable] and [HistoryRepository.undoAction].
///
/// Every write that can be undone is wrapped in `runUndoable`, which returns
/// exactly the change-log rows that write made — visible or not, so Undo
/// still works while change tracking is switched off. The screen keeps the
/// [UndoableAction] and hands it to [settingsUndoAction] later, so Undo
/// still works after the sheet that made the change has closed, and it can
/// never touch a change something else made in the meantime.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';

/// Runs [write] as one undoable action and returns what it changed. The
/// result may be empty (nothing was logged, e.g. a refused write); callers
/// then show no Undo button.
Future<UndoableAction> runSettingsWrite(
  HistoryRepository history,
  Future<void> Function() write,
) => history.runUndoable(write);

/// A short message for an undo that could not be applied, or null when it
/// worked.
String? undoProblemText(UndoResult result) => switch (result) {
  UndoApplied() => null,
  UndoAlreadyDone() => 'That change was already undone.',
  UndoConflict(:final reason) =>
    "Can't undo: $reason. Check the change history.",
  UndoNotFound() => "Can't undo: that change is no longer there.",
};

/// The Undo callback for a toast: undoes exactly [action] through [history].
/// Take [messenger] and [history] before the sheet that made the change
/// closes, so the toast and the undo both still work afterwards.
VoidCallback settingsUndoAction(
  ScaffoldMessengerState messenger,
  HistoryRepository history,
  UndoableAction action,
) => () {
  history
      .undoAction(action)
      .then((UndoResult result) {
        final String? problem = undoProblemText(result);
        if (problem != null) showSettingsToast(messenger, problem);
      })
      .catchError((Object _) {
        showSettingsToast(messenger, "Couldn't undo that. Try again.");
      });
};

/// Runs [write] as one undoable change, then shows [message] with Undo.
/// A failed write shows [failureMessage] instead.
Future<void> trackedSettingsWrite({
  required ScaffoldMessengerState messenger,
  required HistoryRepository history,
  required Future<void> Function() write,
  required String message,
  String failureMessage = "Couldn't save that. Try again.",
}) async {
  try {
    final UndoableAction action = await runSettingsWrite(history, write);
    showSettingsToast(
      messenger,
      message,
      actionLabel: action.isEmpty ? null : 'Undo',
      onAction: action.isEmpty
          ? null
          : settingsUndoAction(messenger, history, action),
    );
  } catch (_) {
    showSettingsToast(messenger, failureMessage);
  }
}

/// Shows a pill toast over the page. Settings is not a dock page, so the
/// toast sits at the bottom like the design's 28 px padding.
void showSettingsToast(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: Colors.transparent,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        duration: const Duration(seconds: 5),
        content: AuroraToast(
          message: message,
          semanticLabel: message,
          actionLabel: actionLabel,
          onAction: actionLabel == null
              ? null
              : () {
                  messenger.hideCurrentSnackBar();
                  onAction?.call();
                },
        ),
      ),
    );
}
