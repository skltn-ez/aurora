/// The bottom of the Talk screen: hint chips, the text field with the camera
/// button and Send or Speak, or the listening bar while the microphone is open.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'talk_fix.dart';
import 'talk_widgets.dart';

class TalkComposer extends StatelessWidget {
  const TalkComposer({
    super.key,
    required this.hints,
    required this.listening,
    required this.partial,
    required this.level,
    required this.draft,
    required this.onDraftChanged,
    required this.onSend,
    required this.onCamera,
    required this.onSpeak,
    required this.onStop,
    this.fixHintText,
    this.onCancelFix,
    this.focusNode,
  });

  final List<String> hints;
  final bool listening;
  final String partial;
  final double level;
  final TextEditingController draft;

  /// Called on every keystroke so the page can switch Speak to Send.
  final VoidCallback onDraftChanged;

  /// Sends typed text, a spoken phrase or a hint chip.
  final ValueChanged<String> onSend;
  final VoidCallback? onCamera;
  final VoidCallback onSpeak;
  final VoidCallback onStop;

  /// When set, the hint chips give way to the correction row.
  final String? fixHintText;
  final VoidCallback? onCancelFix;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool hasDraft = draft.text.trim().isNotEmpty;
    final bool fixing = onCancelFix != null && fixHintText != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (fixing)
          TalkFixRow(hint: fixHintText!, onCancel: onCancelFix!)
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
                onPressed: () => onSend(hints[i]),
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (listening) ...<Widget>[
          if (partial.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  partial,
                  style: theme.text.body15.copyWith(color: c.ink),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          TalkListeningBar(level: level, partial: partial, onStop: onStop),
        ] else
          Container(
            height: 60,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              children: <Widget>[
                AuroraIconButton(
                  icon: Icon(
                    Icons.photo_camera_outlined,
                    size: 24,
                    color: c.ink,
                  ),
                  semanticLabel: 'Take a food photo',
                  onPressed: onCamera,
                  backgroundColor: const Color(0x00000000),
                  foregroundColor: c.ink,
                  iconSize: 24,
                  visualSize: 44,
                ),
                Expanded(
                  child: TextField(
                    controller: draft,
                    focusNode: focusNode,
                    onChanged: (_) => onDraftChanged(),
                    onSubmitted: onSend,
                    textInputAction: TextInputAction.send,
                    style: theme.text.input17.copyWith(color: c.ink),
                    cursorColor: c.actionBlue,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Remind me to…',
                      hintStyle: theme.text.input17.copyWith(color: c.mute),
                      contentPadding: const EdgeInsets.symmetric(vertical: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (hasDraft)
                  _RoundAction(
                    icon: Icons.arrow_upward,
                    label: 'Send',
                    color: c.actionBlue,
                    iconColor: c.white,
                    onTap: () => onSend(draft.text),
                  )
                else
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
