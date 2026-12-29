/// The conversation list on the Talk screen: bubbles and cards, the "Working
/// on it" line, or the empty state before anything has been said.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../../shell/shell_tab.dart';
import '../habits/habit_sheet.dart';
import '../money/wish_sheet.dart';
import '../shared/shared.dart';
import '../today/event_sheet.dart';
import '../today/task_sheet.dart';
import 'talk_select.dart';
import 'talk_widgets.dart';

class TalkChatList extends ConsumerWidget {
  const TalkChatList({
    super.key,
    required this.controller,
    required this.entries,
    required this.thinking,
    required this.faded,
    required this.actionFor,
    required this.onUndo,
    required this.onConfirm,
    required this.onReject,
    this.onEdit,
    this.fixingId,
    this.onFix,
    this.selected,
    this.onSelect,
    this.padding = EdgeInsets.zero,
  });

  final ScrollController controller;
  final List<ChatEntry> entries;
  final bool thinking;

  /// Cards the user just undid, shown faded.
  final Set<String> faded;

  /// The handler for a text answer's button.
  final VoidCallback? Function(TextAction? action) actionFor;
  final ValueChanged<CardEntry>? onEdit;
  final ValueChanged<CardEntry> onUndo;
  final ValueChanged<CardEntry> onConfirm;
  final ValueChanged<CardEntry> onReject;

  /// The heard message being corrected, when there is one.
  final String? fixingId;

  /// Starts correcting a heard message.
  final ValueChanged<UserEntry>? onFix;

  /// The messages picked for deleting, or null when none are being picked.
  final Set<String>? selected;

  /// Picks or unpicks a message: a long press, or a tap while picking.
  final ValueChanged<ChatEntry>? onSelect;

  /// Room kept clear for the floating top bar and bottom controls.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty && !thinking) {
      // Scrolls when large text and the keyboard leave little room.
      return Padding(
        padding: padding,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) =>
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: math.max(0, box.maxHeight - 24),
                  ),
                  child: const Center(
                    child: AuroraEmptyState(
                      inCard: false,
                      message:
                          'Tell me what to add, remember or look up. '
                          'The chips below are a good place to start.',
                    ),
                  ),
                ),
              ),
        ),
      );
    }
    return ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(16, padding.top, 16, padding.bottom),
      children: <Widget>[
        for (final ChatEntry entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _selectable(entry, _tile(context, ref, entry)),
          ),
        if (thinking)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: TalkThinkingBubble(),
          ),
      ],
    );
  }

  Widget _selectable(ChatEntry entry, Widget tile) {
    final ValueChanged<ChatEntry>? select = onSelect;
    if (select == null) return tile;
    return TalkSelectable(
      key: ValueKey<String>('talk-message-${entry.id}'),
      label: switch (entry) {
        UserEntry user => 'You: ${user.text}',
        TextEntry text => text.text,
        CardEntry card => '${card.label}. ${card.title}. ${card.detail}',
      },
      selected: selected?.contains(entry.id),
      onSelect: () => select(entry),
      child: tile,
    );
  }

  Widget _tile(BuildContext context, WidgetRef ref, ChatEntry entry) {
    return switch (entry) {
      UserEntry user => TalkUserBubble(
        entry: user,
        showFix: user.canFix && !thinking && onFix != null,
        fixing: fixingId == user.id,
        onFix: onFix == null ? null : () => onFix!(user),
      ),
      TextEntry text when text.list != null => TalkListCard(
        entry: text,
        onOpen: (TalkListRow row) =>
            _openRow(context, ref, row, text.list!.day),
      ),
      TextEntry text => TalkTextBubble(
        entry: text,
        onAction: actionFor(text.action),
      ),
      CardEntry card =>
        card.isTimer
            ? TalkTimerCard(
                entry: card,
                faded: faded.contains(card.id),
                onUndo: card.canUndo ? () => onUndo(card) : null,
              )
            : TalkCardView(
                entry: card,
                faded: faded.contains(card.id),
                onEdit: onEdit == null ? null : () => onEdit!(card),
                onUndo: card.canUndo ? () => onUndo(card) : null,
                onConfirm: card.state == CardState.asking
                    ? () => onConfirm(card)
                    : null,
                onReject: card.state == CardState.asking
                    ? () => onReject(card)
                    : null,
              ),
    };
  }

  /// Opens the place the row stands for: the task and event sheets, the habit
  /// sheet, or the Food and Money tabs.
  void _openRow(
    BuildContext context,
    WidgetRef ref,
    TalkListRow row,
    String day,
  ) {
    switch (row.type) {
      case TalkListRowType.task:
        showTaskSheet(context, taskId: row.id, day: day);
      case TalkListRowType.event:
        showEventSheet(context, row.id);
      case TalkListRowType.habit:
        showHabitSheet(context, row.id);
      case TalkListRowType.meal:
        ref.read(shellTabProvider.notifier).select(ShellTabIndex.food);
        _closeTalk(context);
      case TalkListRowType.expense:
        ref.read(shellTabProvider.notifier).select(ShellTabIndex.money);
        _closeTalk(context);
      case TalkListRowType.wish:
        showWishSheet(context, row.id);
    }
  }

  void _closeTalk(BuildContext context) {
    final NavigatorState? navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) navigator.pop();
  }
}
