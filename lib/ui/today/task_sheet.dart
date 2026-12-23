/// The task sheet: name, day, time, reminder lead, repeat, done and delete.
/// Works for a new task (no [taskId]) and for an existing occurrence.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'group_chips.dart';
import 'group_sheet.dart';
import 'reminder_picker.dart';
import 'sheet_bits.dart';
import 'today_format.dart';
import 'today_toast.dart';

/// Opens the task sheet. With no [taskId] it creates a task on [day]
/// (today by default); with one it edits that occurrence on [day].
Future<void> showTaskSheet(
  BuildContext context, {
  String? taskId,
  String? day,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: taskId == null ? 'New task' : 'Edit task',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _TaskSheet(pageContext: context, taskId: taskId, day: day),
  );
}

class _TaskSheet extends ConsumerStatefulWidget {
  const _TaskSheet({required this.pageContext, this.taskId, this.day});

  /// The page under the sheet, for toasts that must outlive the sheet.
  final BuildContext pageContext;
  final String? taskId;

  /// The occurrence day being edited; null means today for a new task.
  final String? day;

  @override
  ConsumerState<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends ConsumerState<_TaskSheet> {
  static const List<(String, String)> _repeats = <(String, String)>[
    ('', 'Never'),
    ('day', 'Every day'),
    ('weekday', 'Weekdays'),
    ('week', 'Every week'),
  ];

  final SheetCloseController _close = SheetCloseController();
  final TextEditingController _title = TextEditingController();

  late String _day;
  int? _time;
  int _lead = 0;
  String _repeat = '';
  String? _groupId;
  bool _done = false;
  bool _loaded = false;
  bool _dayDirty = false;
  bool _saving = false;
  bool _deleted = false;
  TaskOccurrence? _occurrence;

  bool get _isNew => widget.taskId == null;

  /// The occurrence day this sheet edits (today for a new task).
  String get _occurrenceDay => widget.day ?? ref.read(appClockProvider).today();

  @override
  void initState() {
    super.initState();
    _day = _occurrenceDay;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _load(TaskOccurrence? occurrence, Map<String, Setting> settings) {
    if (_loaded) return;
    if (_isNew) {
      _loaded = true;
      _lead = SettingsRepository.intOf(
        settings,
        SettingKeys.reminderLeadMinutes,
        fallback: 0,
      );
      return;
    }
    // A null occurrence means the provider is still loading (or the task is
    // gone); wait for the real row before filling the fields once.
    if (occurrence == null) return;
    _loaded = true;
    final Task task = occurrence.task;
    _title.text = task.title;
    _time = task.timeMinutes;
    _lead = task.reminderLeadMinutes;
    _repeat = task.repeat;
    _groupId = task.groupId;
    _done = occurrence.done;
    // The day picker edits the task's own day — for a repeating task that is
    // the series start, not the occurrence day the sheet was opened on.
    if (!_dayDirty) _day = task.day;
  }

  int _defaultTime(Map<String, Setting> settings) => SettingsRepository.intOf(
    settings,
    SettingKeys.defaultReminderMinutes,
    fallback: 540,
  );

  /// Writes the edits, then lets the sheet close. A second close while a
  /// write is in flight is vetoed so nothing saves twice.
  Future<bool> _save() async {
    if (_saving || _deleted) return _deleted;
    _saving = true;
    try {
      final String title = _title.text
          .replaceAll(RegExp(r'\s*\n\s*'), ' ')
          .trim();
      final TaskRepository repo = ref.read(taskRepositoryProvider);
      final AppClock clock = ref.read(appClockProvider);
      final HistoryRepository history = ref.read(historyRepositoryProvider);
      final Map<String, Setting> settings =
          ref.read(settingsProvider).value ?? const <String, Setting>{};
      if (_isNew) {
        if (title.isEmpty) return true;
        final UndoableAction action = await history.runUndoable(
          () => repo.createTask(
            title: title,
            day: _day,
            timeMinutes: _time,
            reminderLeadMinutes: _lead,
            repeat: _repeat,
            source: 'user',
            who: 'user',
            groupId: _groupId,
          ),
        );
        _toast('$title added', undo: action);
        return true;
      }
      final TaskOccurrence? occurrence = _occurrence;
      if (occurrence == null || title.isEmpty) return true;
      // The sheet keeps the copy it loaded with; Mark as done or an Undo
      // may have changed the task since, so re-read before comparing.
      final List<TaskOccurrence> fresh = await repo.occurrencesBetween(
        _occurrenceDay,
        addDays(_occurrenceDay, 400),
      );
      TaskOccurrence? current;
      for (final TaskOccurrence o in fresh) {
        if (o.task.id == occurrence.task.id) {
          current = o;
          break;
        }
      }
      if (current == null) return true;
      final Task task = current.task;
      final String? zone = _time == null
          ? null
          : task.timeZone ?? defaultZone(settings, clock);
      final Task updated = task.copyWith(
        title: title,
        day: _day,
        timeMinutes: Value<int?>(_time),
        timeZone: Value<String?>(zone),
        reminderLeadMinutes: _lead,
        repeat: _repeat,
      );
      if (updated.title != task.title ||
          updated.day != task.day ||
          updated.timeMinutes != task.timeMinutes ||
          updated.timeZone != task.timeZone ||
          updated.reminderLeadMinutes != task.reminderLeadMinutes ||
          updated.repeat != task.repeat) {
        await repo.updateTask(updated, who: 'user');
      }
      return true;
    } catch (_) {
      _toast('Could not save that task');
      return true;
    } finally {
      _saving = false;
    }
  }

  void _toast(String message, {UndoableAction? undo}) {
    if (!widget.pageContext.mounted) return;
    final HistoryRepository? history = undo == null
        ? null
        : ref.read(historyRepositoryProvider);
    showTodayToast(
      widget.pageContext,
      message: message,
      actionLabel: undo == null ? null : 'Undo',
      onAction: undo == null || history == null
          ? null
          : todayUndoAction(widget.pageContext, history, undo),
      bottomPadding: 98,
    );
  }

  Future<void> _toggleDone() async {
    if (_isNew) {
      await _close.close();
      return;
    }
    final TaskOccurrence? occurrence = _occurrence;
    if (occurrence == null) return;
    final bool done = !_done;
    Bill? bill;
    if (done) {
      for (final Bill b
          in ref.read(openBillsProvider).value ?? const <Bill>[]) {
        if (b.taskId == occurrence.task.id) bill = b;
      }
    }
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    try {
      final UndoableAction action = await history.runUndoable(() async {
        if (bill != null) {
          await ref.read(moneyRepositoryProvider).payBill(bill.id);
        } else {
          await ref
              .read(taskRepositoryProvider)
              .setDone(occurrence.task.id, _occurrenceDay, done);
        }
      });
      _toast(
        bill != null
            ? '${bill.title} bill paid, '
                  '${moneyText(bill.amountMinor, currency: ref.read(currencyProvider))}'
            : done
            ? '${occurrence.task.title} is done'
            : '${occurrence.task.title} is back on your list',
        undo: action,
      );
      setState(() => _done = done);
    } catch (_) {
      _toast('Could not update that task');
    }
  }

  Future<void> _setGroup(String? groupId) async {
    if (groupId == _groupId) return;
    if (_isNew) {
      setState(() => _groupId = groupId);
      return;
    }
    final TaskOccurrence? occ = _occurrence;
    if (occ == null) return;
    final String? prev = _groupId;
    setState(() => _groupId = groupId);
    try {
      await ref.read(taskRepositoryProvider).setGroup(occ.task.id, groupId);
    } catch (_) {
      if (mounted) setState(() => _groupId = prev);
      _toast('Could not save that task');
    }
  }

  Future<void> _addGroup() async {
    final TaskOccurrence? occ = _occurrence;
    final TaskGroup? g = await showGroupSheet(
      widget.pageContext,
      forTaskId: _isNew ? null : occ?.task.id,
    );
    if (!mounted || g == null) return;
    setState(() => _groupId = g.id);
  }

  Future<void> _delete() async {
    if (_isNew || _occurrence == null) return;
    _deleted = true;
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    try {
      final UndoableAction action = await history.runUndoable(
        () => ref
            .read(taskRepositoryProvider)
            .deleteTask(widget.taskId!, who: 'user'),
      );
      _toast('${_occurrence!.task.title} deleted', undo: action);
    } catch (_) {
      _deleted = false;
      _toast('Could not delete that task');
      return;
    }
    await _close.close();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AppClock clock = ref.watch(appClockProvider);
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final String today = clock.today();

    TaskOccurrence? occurrence;
    if (!_isNew) {
      occurrence = ref
          .watch(
            taskSheetProvider((taskId: widget.taskId!, day: _occurrenceDay)),
          )
          .value;
    }
    _occurrence = occurrence;
    _load(occurrence, settings);

    return SheetPopGuard(
      controller: _close,
      onClose: _save,
      child: AuroraSheetBody(
        header: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: AuroraTextField(
                controller: _title,
                hintText: 'Task name',
                // A long name wraps onto a second line.
                minLines: 1,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                semanticLabel: 'Task name',
                autofocus: _isNew,
                filled: false,
                borderRadius: 8,
                minHeight: 44,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                style: theme.text.input24Semi.copyWith(color: c.ink),
              ),
            ),
            SheetCloseButton(onPressed: _close.close),
          ],
        ),
        footer: AuroraPillButton(
          label: _isNew
              ? 'Add task'
              : _done
              ? 'Mark as not done'
              : 'Mark as done',
          expanded: true,
          minHeight: 56,
          onPressed: _toggleDone,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SheetLabel('Day'),
            SheetChipRow(
              children: <Widget>[
                for (final String day in dayChoices(_day, today: today))
                  SheetChip(
                    label: dayChoiceLabel(day, today: today),
                    selected: day == _day,
                    semanticLabel: 'Day ${dayChoiceLabel(day, today: today)}',
                    onTap: () => setState(() {
                      _day = day;
                      _dayDirty = true;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  Text(
                    'Time',
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  if (_time == null)
                    SheetChip(
                      label: 'Add a time',
                      selected: false,
                      semanticLabel: 'Add a time',
                      onTap: () =>
                          setState(() => _time = _defaultTime(settings)),
                    )
                  else
                    AuroraStepper(
                      value: clockText(_time!),
                      semanticLabel: 'Time',
                      decreaseLabel: 'Less, time',
                      increaseLabel: 'More, time',
                      onDecrease: () => setState(
                        () => _time = ((_time! - 15) % 1440 + 1440) % 1440,
                      ),
                      onIncrease: () =>
                          setState(() => _time = (_time! + 15) % 1440),
                    ),
                ],
              ),
            ),
            if (_time != null) ...<Widget>[
              const SizedBox(height: 16),
              const SheetLabel('Remind me this early'),
              ReminderLeadPicker(
                value: _lead,
                startMinutes: _time,
                onChanged: (int m) => setState(() => _lead = m),
              ),
            ],
            const SizedBox(height: 16),
            const SheetLabel('Group'),
            GroupChips(
              groups: groups,
              selectedGroupId: _groupId,
              onSelected: _setGroup,
              onAdd: _addGroup,
            ),
            const SizedBox(height: 16),
            const SheetLabel('Repeat'),
            SheetChipRow(
              children: <Widget>[
                for (final (String value, String label) in _repeats)
                  SheetChip(
                    label: label,
                    selected: value == _repeat,
                    semanticLabel: 'Repeat $label',
                    onTap: () => setState(() => _repeat = value),
                  ),
              ],
            ),
            if (!_isNew)
              SizedBox(
                height: 48,
                width: double.infinity,
                child: AuroraPressable(
                  onTap: _delete,
                  semanticLabel: 'Delete task',
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      'Delete',
                      style: theme.text.button15.copyWith(color: c.red),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
