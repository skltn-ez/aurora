/// The bottom of the Talk screen: the note line or hint chips, and the box
/// that grows with the words in it.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'talk_fix.dart';
import 'talk_listening.dart';

class TalkComposer extends StatelessWidget {
  const TalkComposer({
    super.key,
    required this.hints,
    required this.listening,
    required this.missed,
    required this.spoke,
    required this.level,
    required this.draft,
    required this.onDraftChanged,
    required this.onSend,
    required this.onHint,
    required this.onCamera,
    required this.onSpeak,
    required this.onStop,
    this.fixHintText,
    this.onCancelFix,
    this.focusNode,
    this.scrollController,
  });

  final List<String> hints;
  final bool listening;
  final bool missed;

  /// True once a listen has put words in the box, until the box is cleared.
  final bool spoke;

  /// Loudness 0 to 1 from [VoiceLevel].
  final double level;
  final TextEditingController draft;

  /// Called on every keystroke so the page can update the box and stop a
  /// listen that is still running.
  final VoidCallback onDraftChanged;

  /// Sends what is in the box.
  final ValueChanged<String> onSend;

  /// Sends a hint chip.
  final ValueChanged<String> onHint;
  final VoidCallback? onCamera;
  final VoidCallback onSpeak;
  final VoidCallback onStop;

  /// When set, hint chips give way to the correction row.
  final String? fixHintText;
  final VoidCallback? onCancelFix;
  final FocusNode? focusNode;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool hasDraft = draft.text.trim().isNotEmpty;
    final bool fixing = onCancelFix != null && fixHintText != null;
    final String? note = listening
        ? kTalkListening
        : missed
        ? kTalkMissed
        : spoke && hasDraft
        ? kTalkCheckWords
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (fixing)
          TalkFixRow(hint: fixHintText!, onCancel: onCancelFix!)
        else if (note != null)
          TalkNoteRow(text: note, listening: listening, level: level)
        else if (hints.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: hints.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int i) => AuroraChip(
                label: hints[i],
                onPressed: () => onHint(hints[i]),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              if (!listening && !hasDraft)
                AuroraIconButton(
                  icon: Icon(
                    Icons.photo_camera_outlined,
                    size: 24,
                    color: c.ink,
                  ),
                  semanticLabel: 'Take a food photo',
                  onPressed: onCamera,
                  backgroundColor: c.card.withValues(alpha: 0),
                  foregroundColor: c.ink,
                  iconSize: 24,
                  visualSize: 44,
                ),
              Expanded(
                key: const ValueKey<String>('talk-box'),
                child: Padding(
                  padding: EdgeInsets.only(
                    left: listening || hasDraft ? 12 : 0,
                  ),
                  child: TextField(
                    controller: draft,
                    focusNode: focusNode,
                    scrollController: scrollController,
                    onChanged: (_) => onDraftChanged(),
                    onSubmitted: onSend,
                    textInputAction: TextInputAction.send,
                    keyboardType: TextInputType.multiline,
                    minLines: 1,
                    maxLines: 4,
                    style: theme.text.input17.copyWith(color: c.ink),
                    cursorColor: c.accent,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: listening ? 'Say it…' : 'Remind me to…',
                      hintStyle: theme.text.input17.copyWith(color: c.mute),
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (listening)
                TalkStopButton(onPressed: onStop)
              else if (hasDraft) ...<Widget>[
                _PlainMic(onTap: onSpeak),
                const SizedBox(width: 4),
                _RoundAction(
                  icon: Icons.arrow_upward,
                  label: 'Send',
                  color: c.accent,
                  iconColor: c.white,
                  onTap: () => onSend(draft.text),
                ),
              ] else
                _RoundAction(
                  icon: Icons.mic_none,
                  label: 'Speak',
                  color: c.pill,
                  iconColor: c.onpill,
                  onTap: onSpeak,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _PlainMic extends StatelessWidget {
  const _PlainMic({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: 'Speak',
      child: SizedBox(
        width: 44,
        height: 46,
        child: Center(child: Icon(Icons.mic_none, size: 22, color: c.ink)),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: iconColor),
      ),
    );
  }
}
