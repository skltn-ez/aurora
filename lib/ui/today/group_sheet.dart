/// The group sheet: name, colour, save/add, and delete for an existing group.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'group_chips.dart';
import 'sheet_bits.dart';
import 'today_toast.dart';

/// Opens the group sheet. Returns the created or saved group, or null when the
/// sheet was dismissed or the group was deleted.
Future<TaskGroup?> showGroupSheet(
  BuildContext context, {
  TaskGroup? existing,
  String? forTaskId,
}) {
  final String label = existing == null ? 'New group' : 'Change group';
  return showAuroraBottomSheet<TaskGroup?>(
    context: context,
    semanticLabel: label,
    builder: (BuildContext sheetContext) => _GroupSheet(
      pageContext: context,
      existing: existing,
      forTaskId: forTaskId,
    ),
  );
}

class _GroupSheet extends ConsumerStatefulWidget {
  const _GroupSheet({
    required this.pageContext,
    required this.existing,
    required this.forTaskId,
  });

  /// The page under the sheet, for toasts that must outlive the sheet.
  final BuildContext pageContext;
  final TaskGroup? existing;
  final String? forTaskId;

  @override
  ConsumerState<_GroupSheet> createState() => _GroupSheetState();
}

class _GroupSheetState extends ConsumerState<_GroupSheet> {
  final SheetCloseController _close = SheetCloseController();
  final TextEditingController _name = TextEditingController();

  late int _color;
  bool _saving = false;
  bool _loadedColor = false;
  bool _done = false;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final TaskGroup? existing = widget.existing;
    if (existing != null) {
      _name.text = existing.name;
      _color = existing.color;
      _loadedColor = true;
    } else {
      // Placeholder until nextColor() resolves; first valid color as fallback.
      _color = kGroupColors.first.$2;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _trimmed => _name.text.trim();

  bool _taken(List<TaskGroup> groups) {
    final String name = _trimmed.toLowerCase();
    if (name.isEmpty) return false;
    for (final TaskGroup g in groups) {
      if (!_isNew && g.id == widget.existing!.id) continue;
      if (g.name.trim().toLowerCase() == name) return true;
    }
    return false;
  }

  String _cta(bool taken) {
    final String name = _trimmed;
    if (name.isEmpty) return 'Give it a name first';
    if (taken) return 'You already have $name';
    if (_isNew) return 'Add $name';
    return 'Save';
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

  Future<void> _pickNextColor() async {
    if (_loadedColor || _done) return;
    try {
      final int color = await ref.read(groupRepositoryProvider).nextColor();
      if (!mounted || _loadedColor || _done) return;
      setState(() {
        _color = color;
        _loadedColor = true;
      });
    } catch (_) {
      if (mounted && !_loadedColor) {
        setState(() => _loadedColor = true);
      }
    }
  }

  Future<void> _save(List<TaskGroup> groups) async {
    if (_saving || _done) return;
    final String name = _trimmed;
    if (name.isEmpty || _taken(groups)) return;
    _saving = true;
    try {
      final GroupRepository repo = ref.read(groupRepositoryProvider);
      TaskGroup result;
      if (_isNew) {
        result = await repo.createGroup(name: name, color: _color);
        final String? forTaskId = widget.forTaskId;
        if (forTaskId != null) {
          await ref
              .read(taskRepositoryProvider)
              .setGroup(forTaskId, result.id, who: 'user');
        }
      } else {
        result = await repo.updateGroup(
          widget.existing!.id,
          name: name,
          color: _color,
        );
      }
      _done = true;
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      _toast('Could not save that group');
    } finally {
      _saving = false;
    }
  }

  Future<void> _delete() async {
    final TaskGroup? existing = widget.existing;
    if (existing == null || _saving || _done) return;
    _saving = true;
    try {
      final HistoryRepository history = ref.read(historyRepositoryProvider);
      final UndoableAction action = await history.runUndoable(
        () => ref.read(groupRepositoryProvider).deleteGroup(existing.id),
      );
      _done = true;
      if (mounted) {
        Navigator.of(context).pop(null);
      }
      _toast('${existing.name} deleted. Its tasks stay', undo: action);
    } catch (_) {
      _saving = false;
      _toast('Could not delete that group');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Resolve the default colour once for a new group.
    if (_isNew && !_loadedColor) {
      _pickNextColor();
    }
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final bool taken = _taken(groups);
    final String cta = _cta(taken);
    final bool canSave = _trimmed.isNotEmpty && !taken && !_saving;

    return SheetPopGuard(
      controller: _close,
      onClose: () async => true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _isNew ? 'New group' : 'Change group',
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                ),
              ),
              SheetCloseButton(onPressed: _close.close),
            ],
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
              child: Semantics(
                label: 'Group name',
                textField: true,
                child: TextField(
                  controller: _name,
                  onChanged: (_) => setState(() {}),
                  maxLength: 20,
                  autofocus: _isNew,
                  style: theme.text.input17.copyWith(color: c.ink),
                  cursorColor: c.actionBlue,
                  decoration: InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    hintText: 'Work, family, exams\u2026',
                    hintStyle: theme.text.input17.copyWith(color: c.mute),
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(groups),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Colour', style: theme.text.body15.copyWith(color: c.mute)),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (final (String colorName, int value) in kGroupColors)
                Expanded(
                  child: _ColorDot(
                    name: colorName,
                    color: Color(value),
                    selected: _color == value,
                    onTap: () => setState(() => _color = value),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: cta,
            expanded: true,
            minHeight: 56,
            onPressed: canSave ? () => _save(groups) : null,
          ),
          if (!_isNew)
            SizedBox(
              height: 48,
              width: double.infinity,
              child: AuroraPressable(
                onTap: _delete,
                semanticLabel: 'Delete group',
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    'Delete group',
                    style: theme.text.button15.copyWith(color: c.red),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    return Semantics(
      button: true,
      label: name,
      toggled: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: c.card, width: 3),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: selected ? c.ink : const Color(0x00000000),
                    spreadRadius: selected ? 2 : 0,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
