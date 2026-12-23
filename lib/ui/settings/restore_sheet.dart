/// The "Put this copy back?" confirmation: shows what the file holds, then
/// replaces everything through [DataPort.putBack]. While it works, both
/// buttons are off and the sheet cannot be closed.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'settings_format.dart';
import 'settings_services.dart';
import 'settings_undo.dart';

const String restoreSuccessMessage = 'Your copy is back.';
const String restoreFailureMessage =
    "Couldn't put the copy back. Nothing was changed.";

/// The message for a refused copy.
String restoreProblemMessage(RestoreProblem problem) => switch (problem) {
  RestoreProblem.notAurora => "That file isn't an Aurora copy.",
  RestoreProblem.newerVersion =>
    'That copy comes from a newer Aurora. Update first.',
  RestoreProblem.damaged => 'That copy is damaged. Nothing was changed.',
};

/// The message for any error while picking, previewing or restoring a copy.
String restoreErrorMessage(Object error) => error is RestoreException
    ? restoreProblemMessage(error.problem)
    : restoreFailureMessage;

/// "Made on Thursday, 24 December", in the phone's time zone.
String restoreMadeOn(DateTime exportedAtUtc) {
  const List<String> weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const List<String> months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final DateTime local = exportedAtUtc.toLocal();
  return 'Made on ${weekdays[local.weekday - 1]}, ${local.day} '
      '${months[local.month - 1]}';
}

/// "12 tasks, 3 habits, 20 meals and 40 money entries".
String restoreSummary(RestorePreview preview) {
  String count(int n, String one, String many) =>
      '${fmtInt(n)} ${n == 1 ? one : many}';
  return '${count(preview.tasks, 'task', 'tasks')}, '
      '${count(preview.habits, 'habit', 'habits')}, '
      '${count(preview.meals, 'meal', 'meals')} and '
      '${count(preview.transactions, 'money entry', 'money entries')}';
}

/// Opens the restore confirmation sheet for [copy]. [preview] was made
/// without writing anything.
Future<void> showRestoreSheet(
  BuildContext context, {
  required DataPort port,
  required String copy,
  required RestorePreview preview,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Put this copy back?',
    // The modal route's drag-to-close cannot be switched off while busy, so
    // the sheet keeps drag off and still closes from Cancel, back or a tap
    // outside while it is not working.
    enableDrag: false,
    builder: (BuildContext sheetContext) =>
        _RestoreSheet(port: port, copy: copy, preview: preview),
  );
}

class _RestoreSheet extends StatefulWidget {
  const _RestoreSheet({
    required this.port,
    required this.copy,
    required this.preview,
  });

  final DataPort port;
  final String copy;
  final RestorePreview preview;

  @override
  State<_RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<_RestoreSheet> {
  bool _busy = false;

  Future<void> _putBack() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await widget.port.putBack(widget.copy);
      message = restoreSuccessMessage;
    } catch (error) {
      message = restoreErrorMessage(error);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    showSettingsToast(messenger, message);
  }

  void _cancel() {
    if (_busy) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final DateTime? made = widget.preview.exportedAtUtc;
    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Put this copy back?',
            style: theme.text.title24.copyWith(color: c.ink),
          ),
          if (made != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              restoreMadeOn(made),
              style: theme.text.body15.copyWith(color: c.mute),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            restoreSummary(widget.preview),
            style: theme.text.body15Semi.copyWith(color: c.ink),
          ),
          const SizedBox(height: 6),
          Text(
            'Everything in Aurora now is replaced. This can\'t be undone. '
            'Export a copy first if you want to keep it.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: 'Put it back',
            kind: AuroraPillButtonKind.danger,
            expanded: true,
            minHeight: 56,
            onPressed: _busy ? null : _putBack,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: AuroraPillButton(
              label: 'Cancel',
              kind: AuroraPillButtonKind.soft,
              minHeight: 56,
              onPressed: _busy ? null : _cancel,
            ),
          ),
        ],
      ),
    );
  }
}
