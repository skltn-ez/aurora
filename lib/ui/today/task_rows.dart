/// The animated checkbox and task row used on Today, Coming up and Agenda.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'kind_mark.dart';

/// The 26 px checkbox from the design, with the tick drawing itself in.
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({
    super.key,
    required this.done,
    required this.semanticLabel,
    this.onTap,
  });

  final bool done;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TaskKindMark(done: done, semanticLabel: semanticLabel, onTap: onTap);
  }
}

/// The line under a task title: optional "Late", the group's colour dot kept
/// on the first text line, and the group name (or other sub text) which may
/// wrap to two lines, the repeats icon after it.
class TaskSubLine extends StatelessWidget {
  const TaskSubLine({
    super.key,
    this.sub = '',
    this.late = false,
    this.groupColor,
    this.repeats = false,
  });

  final String sub;
  final bool late;
  final int? groupColor;
  final bool repeats;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextStyle body15 = theme.text.body15.copyWith(color: c.mute);
    final double lineHeight =
        MediaQuery.textScalerOf(context).scale(body15.fontSize!) *
        (body15.height ?? 1.35);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (late) ...<Widget>[
          Text(
            'Late',
            style: theme.text.body15.copyWith(
              color: c.red,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (groupColor != null) ...<Widget>[
          // Centred on the first line of the text beside it.
          Padding(
            padding: EdgeInsets.only(top: (lineHeight - 10) / 2),
            child: ExcludeSemantics(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Color(groupColor!),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (sub.isNotEmpty)
          Flexible(
            child: Text(
              sub,
              style: body15,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (repeats) ...<Widget>[
          if (sub.isNotEmpty) const SizedBox(width: 6),
          Semantics(
            label: 'Repeats',
            child: Icon(Icons.sync, size: 16, color: c.mute2),
          ),
        ],
      ],
    );
  }
}

/// One Today / Coming up row: kind mark, title, and trailing time/day label.
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.title,
    required this.done,
    required this.repeats,
    required this.trailing,
    required this.checkLabel,
    required this.onToggle,
    required this.onOpen,
    this.isBill = false,
    this.late = false,
    this.sub,
    this.groupColor,
  });

  final String title;
  final bool done;
  final bool repeats;
  final String trailing;
  final String checkLabel;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final bool isBill;
  final bool late;
  final String? sub;

  /// The task group's colour, or null when it has no group.
  final int? groupColor;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String subText = sub ?? '';
    final bool showSub =
        late || subText.isNotEmpty || repeats || groupColor != null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Transform.translate(
            offset: const Offset(-9, 0),
            child: isBill
                ? BillKindMark(
                    done: done,
                    semanticLabel: checkLabel,
                    onTap: onToggle,
                  )
                : TaskKindMark(
                    done: done,
                    semanticLabel: checkLabel,
                    onTap: onToggle,
                  ),
          ),
          Expanded(
            child: AuroraPressable(
              onTap: onOpen,
              semanticLabel: title,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double trailingCap = constraints.maxWidth * 0.58;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  title,
                                  style: theme.text.body16.copyWith(
                                    color: done ? c.mute2 : c.ink,
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : TextDecoration.none,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (showSub)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: TaskSubLine(
                                      sub: subText,
                                      late: late && !done,
                                      groupColor: groupColor,
                                      repeats: repeats,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (trailing.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: trailingCap,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  right: 8,
                                  top: 1,
                                ),
                                child: Text(
                                  trailing,
                                  textAlign: TextAlign.right,
                                  style: theme.text.body15.copyWith(
                                    color: c.mute2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
