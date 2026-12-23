/// The answer card on the Talk screen: a label, a title, a detail line and the
/// Edit, Undo, "Add it" and "Don't add" buttons that fit its state.
library;

import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../shared/shared.dart';

/// Something Aurora added or wants to add.
class TalkCardView extends StatelessWidget {
  const TalkCardView({
    super.key,
    required this.entry,
    required this.faded,
    this.onEdit,
    this.onUndo,
    this.onConfirm,
    this.onReject,
  });

  final CardEntry entry;
  final bool faded;
  final VoidCallback? onEdit;
  final VoidCallback? onUndo;
  final VoidCallback? onConfirm;
  final VoidCallback? onReject;

  static const double _width = 300;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final CardState state = faded ? CardState.undone : entry.state;
    final bool live = state == CardState.added;
    final bool asking = state == CardState.asking;
    final bool gone = state == CardState.undone || state == CardState.declined;

    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedOpacity(
        opacity: gone ? 0.6 : 1,
        duration: AuroraMotion.maybe(context, AuroraMotion.fade),
        child: Container(
          width: _width,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(24),
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                entry.label,
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  style: theme.text.title18.copyWith(color: c.ink),
                  children: <InlineSpan>[
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.blue,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.title,
                          style: theme.text.title18.copyWith(color: c.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  if (entry.detail.isNotEmpty)
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: entry.kind == CardKind.meal
                                ? const Color(0x00000000)
                                : c.peach,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            entry.detail,
                            style: theme.text.body15Medium.copyWith(
                              color: entry.kind == CardKind.meal
                                  ? c.mute2
                                  : c.ink,
                            ),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (live && entry.canEdit && onEdit != null)
                    _CardLink(label: 'Edit', onTap: onEdit),
                  if (live && entry.canUndo && onUndo != null)
                    _CardLink(label: 'Undo', onTap: onUndo),
                ],
              ),
              if (asking) ...<Widget>[
                const SizedBox(height: 8),
                // A Wrap, so the two buttons drop onto two lines at large
                // text sizes instead of overflowing the card.
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    _CardButton(
                      label: 'Add it',
                      primary: true,
                      onTap: onConfirm,
                    ),
                    _CardButton(
                      label: "Don't add",
                      primary: false,
                      onTap: onReject,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CardLink extends StatelessWidget {
  const _CardLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Text(
              label,
              style: theme.text.link.copyWith(color: theme.link),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback? onTap;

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
          color: primary ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.text.button15.copyWith(
            color: primary ? c.onpill : c.ink,
          ),
        ),
      ),
    );
  }
}
