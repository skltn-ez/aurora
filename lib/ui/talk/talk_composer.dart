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
    this.voiceEnabled = true,
    this.sendAlways = false,
    this.cameraLabel = 'Take a food photo',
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

  /// False on the web panel: no microphone and no speaking controls.
  final bool voiceEnabled;

  /// True on the web panel: Send is always offered.
  final bool sendAlways;

  /// The camera button's screen reader label and tooltip.
  final String cameraLabel;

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
    final bool chips = !fixing && note == null && hints.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (fixing)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TalkFixRow(hint: fixHintText!, onCancel: onCancelFix!),
          )
        else if (note != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TalkNoteRow(
                text: note,
                listening: listening,
                level: level,
              ),
            ),
          )
        else if (chips)
          _HintChips(hints: hints, onHint: onHint),
        if ((fixing || note != null) && !chips) const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AuroraGlassPill(
            radius: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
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
                      semanticLabel: cameraLabel,
                      onPressed: onCamera,
                      backgroundColor: Colors.transparent,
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
                          hintStyle: theme.text.input17.copyWith(color: c.mid),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (listening)
                    TalkStopButton(onPressed: onStop)
                  else if (!voiceEnabled) ...<Widget>[
                    if (sendAlways || hasDraft)
                      _RoundAction(
                        icon: Icons.arrow_upward,
                        label: 'Send',
                        color: c.accent,
                        iconColor: c.white,
                        onTap: () => onSend(draft.text),
                      ),
                  ] else if (hasDraft) ...<Widget>[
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
          ),
        ),
      ],
    );
  }
}

/// The sideways-scrolling row of glass suggestion chips. The extra vertical
/// padding keeps each chip's shadow inside the scroll viewport.
class _HintChips extends StatelessWidget {
  const _HintChips({required this.hints, required this.onHint});

  final List<String> hints;
  final ValueChanged<String> onHint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        hitTestBehavior: HitTestBehavior.deferToChild,
        itemCount: hints.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) =>
            _HintChip(label: hints[i], onTap: () => onHint(hints[i])),
      ),
    );
  }
}

class _HintChip extends StatelessWidget {
  const _HintChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: AuroraGlassPill(
        radius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: theme.text.chip.copyWith(color: c.ink),
            ),
          ),
        ),
      ),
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
