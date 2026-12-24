/// The conversation list on the Talk screen: bubbles and cards, the "Working
/// on it" line, or the empty state before anything has been said.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../shared/shared.dart';
import 'talk_widgets.dart';

class TalkChatList extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty && !thinking) {
      // Scrolls when large text and the keyboard leave little room.
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, box.maxHeight - 48),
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      children: <Widget>[
        for (final ChatEntry entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _tile(entry),
          ),
        if (thinking)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: TalkThinkingBubble(),
          ),
      ],
    );
  }

  Widget _tile(ChatEntry entry) {
    return switch (entry) {
      UserEntry user => TalkUserBubble(
        entry: user,
        showFix: user.canFix && !thinking && onFix != null,
        fixing: fixingId == user.id,
        onFix: onFix == null ? null : () => onFix!(user),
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
}
