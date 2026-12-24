/// Toasts for the Today package. Uses the shared [AuroraToast] inside a
/// floating snack bar so it sits above pages and sheets alike, and so the
/// framework cleans up its timer when the tree unmounts.
library;

import 'package:aurora/data/data.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// Shows [message] as a toast with an optional action such as Undo.
/// [bottomPadding] clears the dock on tab pages (98) or the bottom bar (28).
void showTodayToast(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  double bottomPadding = 28,
}) {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool laptop = LaptopLayout.of(context);
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: laptop
          ? EdgeInsets.fromLTRB(
              0,
              0,
              0,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            )
          : EdgeInsets.fromLTRB(
              16,
              0,
              16,
              bottomPadding + MediaQuery.viewInsetsOf(context).bottom,
            ),
      duration: const Duration(seconds: 5),
      content: AuroraToast(
        message: message,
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

/// The Undo callback for a toast: undoes exactly [action] through [history].
/// When the change can no longer be undone as a whole, the toast says so
/// instead of touching a newer change. [history] and [action] must be read
/// and captured before the sheet that made them closes.
VoidCallback todayUndoAction(
  BuildContext context,
  HistoryRepository history,
  UndoableAction action,
) => () {
  history
      .undoAction(action)
      .then((UndoResult result) {
        if (result is UndoApplied || !context.mounted) return;
        showTodayToast(
          context,
          message: "That changed again, so it can't be undone",
        );
      })
      .catchError((Object _) {
        if (context.mounted) {
          showTodayToast(context, message: 'Could not undo that');
        }
      });
};
