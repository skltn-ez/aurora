/// Settings > Task groups: list groups with colour dot and open-task count,
/// change an existing group, or add a new one.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import '../today/agenda_data.dart' show groupsProvider;
import '../today/group_sheet.dart';
import 'settings_panes_a.dart';
import 'settings_rows.dart';

final _tasksProvider = StreamProvider<List<Task>>((ref) {
  final db = ref.watch(databaseProvider);
  return watchTables(db, [db.tasks], () => db.select(db.tasks).get());
});

/// Settings > Task groups.
class GroupsPane extends ConsumerWidget {
  const GroupsPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final List<Task> tasks = ref.watch(_tasksProvider).value ?? const <Task>[];

    final List<Widget> rows = <Widget>[
      for (final TaskGroup g in groups)
        _GroupRow(
          group: g,
          openCount: _openCount(tasks, g.id),
          onChange: () => showGroupSheet(context, existing: g),
        ),
      SettingsActionRow(
        label: 'New group',
        sub: 'With its own colour',
        cta: 'Add',
        onTap: () => showGroupSheet(context),
      ),
    ];

    return settingsPaneBody(
      rows,
      'Each group has a colour, and you can show just one on Today and in '
      "What's next. Or say it: \"finish the essay in Study\".",
    );
  }

  /// Open tasks in [groupId]. A repeating task counts once.
  static int _openCount(List<Task> tasks, String groupId) {
    int count = 0;
    for (final Task t in tasks) {
      if (t.groupId != groupId) continue;
      final bool repeating = t.repeat.isNotEmpty;
      if (repeating || !t.done) count++;
    }
    return count;
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.group,
    required this.openCount,
    required this.onChange,
  });

  final TaskGroup group;
  final int openCount;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String countLabel = openCount == 1
        ? '1 task to do'
        : '$openCount tasks to do';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: Color(group.color),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    group.name,
                    style: theme.text.button17.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    countLabel,
                    style: theme.text.body15.copyWith(color: c.mute2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _ChangeButton(onTap: onChange, label: 'Change ${group.name}'),
          ],
        ),
      ),
    );
  }
}

class _ChangeButton extends StatelessWidget {
  const _ChangeButton({required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        alignment: Alignment.center,
        child: Text(
          'Change',
          style: theme.text.body15.copyWith(
            fontWeight: FontWeight.w600,
            color: c.ink,
          ),
        ),
      ),
    );
  }
}
