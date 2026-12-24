/// The "Fix what I heard" button and the fixing row on the Talk screen.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

const String kTalkFixLabel = 'Fix what I heard';
const String kTalkFixingLabel = 'Fixing below';
const String kTalkFixHintChange =
    'Change the words, then send. This replaces the old one.';
const String kTalkFixHintEmpty = 'Type it, or tap the mic and say it again.';
const String kTalkFixCancel = 'Cancel';
const String kTalkFixKeptToast =
    "I couldn't use that, so I left the first one as it was.";

String talkFixHint({required bool draftEmpty}) =>
    draftEmpty ? kTalkFixHintEmpty : kTalkFixHintChange;

/// The row that replaces hint chips while the user is correcting a heard
/// message: a hint and a Cancel button.
class TalkFixRow extends StatelessWidget {
  const TalkFixRow({super.key, required this.hint, required this.onCancel});

  final String hint;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Widget words = Text(
      hint,
      style: theme.text.body15.copyWith(color: c.mid, height: 1.35),
    );
    final Widget cancel = AuroraPressable(
      onTap: onCancel,
      semanticLabel: kTalkFixCancel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              kTalkFixCancel,
              style: theme.text.body15.copyWith(
                color: c.link,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
    // Large text needs the whole width for the hint.
    final bool large = MediaQuery.textScalerOf(context).scale(15) > 21;
    return Semantics(
      liveRegion: true,
      container: true,
      child: AuroraGlassPill(
        radius: 24,
        padding: EdgeInsets.fromLTRB(20, large ? 8 : 0, 12, large ? 4 : 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: large
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Align(alignment: Alignment.centerLeft, child: words),
                    cancel,
                  ],
                )
              : Row(
                  children: <Widget>[
                    Expanded(child: words),
                    const SizedBox(width: 12),
                    cancel,
                  ],
                ),
        ),
      ),
    );
  }
}

/// Button under a heard message that starts correcting it.
class TalkFixButton extends StatelessWidget {
  const TalkFixButton({
    super.key,
    required this.fixing,
    required this.onPressed,
  });

  final bool fixing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String label = fixing ? kTalkFixingLabel : kTalkFixLabel;
    return Align(
      alignment: Alignment.centerRight,
      child: AuroraPressable(
        onTap: onPressed,
        semanticLabel: label,
        toggled: fixing,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.only(left: 10, right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.edit_outlined, size: 16, color: c.link),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: theme.text.body15.copyWith(
                      color: c.link,
                      fontWeight: FontWeight.w600,
                    ),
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
