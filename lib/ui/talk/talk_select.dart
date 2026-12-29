/// Picking Talk messages to delete: the check beside each message and the bar
/// that takes the place of the page's title.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// One message that a long press picks. While [selected] is not null a tap
/// anywhere on it picks or unpicks it, and its own buttons rest.
class TalkSelectable extends StatelessWidget {
  const TalkSelectable({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelect,
    required this.child,
  });

  /// The message in words, for screen readers.
  final String label;

  /// Null when no messages are being picked.
  final bool? selected;
  final VoidCallback onSelect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool? picked = selected;
    if (picked == null) {
      // Screen readers use the Delete messages button instead.
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onLongPress: onSelect,
        child: child,
      );
    }
    final AuroraColors c = AuroraTheme.of(context).colors;
    return Semantics(
      container: true,
      checked: picked,
      label: label,
      onTap: onSelect,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSelect,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Icon(
                picked
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 24,
                color: picked ? c.ink : c.mute3,
              ),
              const SizedBox(width: 10),
              Expanded(child: IgnorePointer(child: child)),
            ],
          ),
        ),
      ),
    );
  }
}

/// How many messages are picked, with All and Delete.
class TalkSelectBar extends StatelessWidget {
  const TalkSelectBar({
    super.key,
    required this.count,
    required this.all,
    required this.onCancel,
    required this.onAll,
    required this.onDelete,
  });

  final int count;

  /// Every message is picked, so All unpicks them.
  final bool all;
  final VoidCallback onCancel;
  final VoidCallback onAll;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AuroraIconButton(
          icon: Icon(Icons.close_rounded, size: 22, color: c.ink),
          semanticLabel: 'Stop selecting messages',
          onPressed: onCancel,
          backgroundColor: Colors.transparent,
          foregroundColor: c.ink,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Semantics(
            liveRegion: true,
            child: Text(
              count == 0 ? 'Select messages' : '$count selected',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.text.talkBubble.copyWith(color: c.ink),
            ),
          ),
        ),
        const SizedBox(width: 6),
        AuroraPressable(
          onTap: onAll,
          semanticLabel: all ? 'Select none' : 'Select all',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  all ? 'None' : 'All',
                  style: theme.text.link.copyWith(color: c.link),
                ),
              ),
            ),
          ),
        ),
        AuroraIconButton(
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 22,
            color: count == 0 ? c.mute3 : c.ink,
          ),
          semanticLabel: 'Delete selected messages',
          onPressed: count == 0 ? null : onDelete,
          backgroundColor: Colors.transparent,
        ),
      ],
    );
  }
}

/// Dims [child] and lets it rest while messages are being picked. It keeps its
/// size, so the conversation does not jump.
class TalkWhileSelecting extends StatelessWidget {
  const TalkWhileSelecting({
    super.key,
    required this.selecting,
    required this.child,
  });

  final bool selecting;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: selecting,
    child: ExcludeSemantics(
      excluding: selecting,
      child: ExcludeFocus(
        excluding: selecting,
        child: Opacity(opacity: selecting ? 0.35 : 1, child: child),
      ),
    ),
  );
}
