/// Group chip row for the task sheet.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';

/// A wrapping row of group choices: None, each group with its colour dot, and
/// "+ Add". Matches the design's wrapping chip row (not horizontal scroll).
class GroupChips extends StatelessWidget {
  const GroupChips({
    super.key,
    required this.groups,
    required this.selectedGroupId,
    required this.onSelected,
    required this.onAdd,
  });

  final List<TaskGroup> groups;
  final String? selectedGroupId;
  final ValueChanged<String?> onSelected;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final bool known =
        selectedGroupId == null ||
        groups.any((TaskGroup g) => g.id == selectedGroupId);
    final String? effective = known ? selectedGroupId : null;
    return Semantics(
      container: true,
      label: 'Group',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          _GroupChip(
            label: 'None',
            selected: effective == null,
            semanticLabel: 'Group None',
            onTap: () => onSelected(null),
          ),
          for (final TaskGroup g in groups)
            _GroupChip(
              label: g.name,
              selected: effective == g.id,
              semanticLabel: 'Group ${g.name}',
              dotColor: Color(g.color),
              onTap: () => onSelected(g.id),
            ),
          _GroupChip(
            label: '+ Add',
            selected: false,
            semanticLabel: 'Add group',
            onTap: onAdd,
          ),
        ],
      ),
    );
  }
}

class _GroupChip extends StatelessWidget {
  const _GroupChip({
    required this.label,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color? dot = dotColor;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      toggled: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (dot != null) ...<Widget>[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: theme.text.button15.copyWith(
                    color: selected ? c.onpill : c.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
