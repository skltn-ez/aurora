/// The change sheet for check-in suggestions: what the suggestion would
/// change, written out, and one button that applies it. Nothing changes
/// until that button is pressed.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/checkins/checkin_action.dart';
import '../shared/shared.dart';
import 'agenda_data.dart';
import 'sheet_bits.dart';
import 'today_format.dart';

/// The check-in action stored in a suggestion's [payload], if it holds one.
/// Anything missing or malformed gives null, so a bad payload never stops
/// the banner from working.
CheckInAction? checkInActionOf(Map<String, Object?>? payload) {
  final Object? raw = payload?['action'];
  if (raw is! Map) return null;
  try {
    return CheckInAction.fromJson(raw.cast<String, Object?>());
  } catch (_) {
    return null;
  }
}

/// Opens the change sheet for [suggestion]. It lists what [action] would
/// change; only the main button calls [onAccept], and only after the sheet
/// has popped, so the page can show its toast on a live context.
Future<void> showChangeSheet(
  BuildContext context,
  Suggestion suggestion,
  CheckInAction action, {
  required VoidCallback onAccept,
}) async {
  var chosen = false;
  await showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Suggestion',
    builder: (BuildContext sheetContext) => _ChangeSheet(
      suggestion: suggestion,
      action: action,
      onAccept: () => chosen = true,
    ),
  );
  if (chosen && context.mounted) onAccept();
}

/// One line of the sheet: a label and the sentence under it.
typedef _Change = ({String label, String line});

class _ChangeSheet extends ConsumerStatefulWidget {
  const _ChangeSheet({
    required this.suggestion,
    required this.action,
    required this.onAccept,
  });

  final Suggestion suggestion;
  final CheckInAction action;

  /// Marks the change as chosen; the sheet pops right after.
  final VoidCallback onAccept;

  @override
  ConsumerState<_ChangeSheet> createState() => _ChangeSheetState();
}

class _ChangeSheetState extends ConsumerState<_ChangeSheet> {
  final SheetCloseController _close = SheetCloseController();
  bool _chosen = false;

  void _accept() {
    if (_chosen) return;
    _chosen = true;
    widget.onAccept();
    _close.close();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String today = ref.watch(appClockProvider).today();
    final String currency = ref.watch(currencyProvider);
    final List<_Change> changes = _changesOf(
      widget.action,
      today: today,
      currency: currency,
    );
    return SheetPopGuard(
      controller: _close,
      // Every other way out changes nothing and leaves the suggestion open.
      onClose: () async => true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.suggestion.title,
                      style: theme.text.title24.copyWith(color: c.ink),
                    ),
                    if (widget.suggestion.body.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          widget.suggestion.body,
                          style: theme.text.body15.copyWith(color: c.mute),
                        ),
                      ),
                  ],
                ),
              ),
              SheetCloseButton(onPressed: _close.close),
            ],
          ),
          const SizedBox(height: 8),
          for (final _Change change in changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    change.label,
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // A plain text line, never a fixed-width row: it wraps at
                  // any width and text scale.
                  Text(
                    change.line,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          AuroraPillButton(
            label: _mainLabel(widget.action),
            expanded: true,
            minHeight: 56,
            onPressed: _accept,
          ),
          const SizedBox(height: 8),
          AuroraPillButton(
            label: 'Not now',
            kind: AuroraPillButtonKind.soft,
            expanded: true,
            minHeight: 56,
            onPressed: _close.close,
          ),
        ],
      ),
    );
  }
}

/// The text of the button that applies the change.
String _mainLabel(CheckInAction action) => switch (action) {
  MoveTasks(:final List<TaskMove> moves) ||
  PlanMornings(
    :final List<TaskMove> moves,
  ) => moves.length == 1 ? 'Move it' : 'Move them',
  SetHabitReminder() || SetCategoryLimit() || SetCalorieGoal() => 'Change it',
  CreateBillReminder() => 'Add it',
  // An open day never reaches this sheet; the label is never seen.
  OpenDay() => 'Done',
};

/// Every change [action] makes, in the order the sheet lists them.
List<_Change> _changesOf(
  CheckInAction action, {
  required String today,
  required String currency,
}) => switch (action) {
  MoveTasks(:final List<TaskMove> moves) => _moveChanges(moves, today: today),
  PlanMornings(:final List<TaskMove> moves) => _moveChanges(
    moves,
    today: today,
  ),
  SetHabitReminder(:final int? from, :final int to) => <_Change>[
    (
      label: 'Reminder',
      line: '${from == null ? 'None' : clockText(from)} to ${clockText(to)}',
    ),
  ],
  CreateBillReminder(:final String dueDay) => <_Change>[
    (
      label: action.taskTitle,
      line: 'New task, ${dayLabel(dueDay, today: today)}, ${clockText(540)}',
    ),
  ],
  SetCategoryLimit(:final int from, :final int to) => <_Change>[
    (
      label: 'Monthly limit',
      line:
          '${moneyText(from, currency: currency)} to '
          '${moneyText(to, currency: currency)}',
    ),
  ],
  SetCalorieGoal(:final int from, :final int to) => <_Change>[
    (
      label: 'Daily calories',
      line:
          '${kcalText(from.toDouble())} kcal to ${kcalText(to.toDouble())} kcal',
    ),
  ],
  OpenDay() => const <_Change>[],
};

List<_Change> _moveChanges(List<TaskMove> moves, {required String today}) =>
    <_Change>[
      for (final TaskMove move in moves)
        (label: move.title, line: _moveLine(move, today: today)),
    ];

/// `Today, 1:00 pm to 3:00 pm` on one day, both days named when they differ,
/// and `no time` in place of a start the task never had.
String _moveLine(TaskMove move, {required String today}) {
  final String fromDay = dayLabel(move.fromDay, today: today);
  final String toDay = dayLabel(move.toDay, today: today);
  final String to = clockText(move.toTime);
  final int? fromTime = move.fromTime;
  final String from = fromTime == null ? 'no time' : clockText(fromTime);
  if (move.fromDay == move.toDay) return '$fromDay, $from to $to';
  return '$fromDay, $from to $toDay, $to';
}
