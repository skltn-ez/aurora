/// The six colour themes as small cards, three to a row (two at 200% text on
/// a phone under 360 wide). Each card is drawn in its own colours, in the
/// light or dark mode the app is showing now, as in the design's `looks`.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// Pick a colour theme from six previews. Tapping one calls [onSelected]; the
/// caller saves it, so Undo and History work the same as the other rows.
class LookPreviews extends StatelessWidget {
  const LookPreviews({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// The theme in use, which gets the ring and the bold name.
  final AuroraLook selected;

  final ValueChanged<AuroraLook> onSelected;

  @override
  Widget build(BuildContext context) {
    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final bool twoPerRow = textScale > 1.5 && screenWidth < 360;
    final int perRow = twoPerRow ? 2 : 3;
    final List<AuroraLook> looks = AuroraLook.values;

    final List<Widget> rows = <Widget>[];
    for (int start = 0; start < looks.length; start += perRow) {
      if (rows.isNotEmpty) {
        rows.add(const SizedBox(height: 12));
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (int col = 0; col < perRow; col++) ...<Widget>[
              if (col > 0) const SizedBox(width: 10),
              Expanded(
                child: start + col < looks.length
                    ? _LookPreview(
                        look: looks[start + col],
                        selected: looks[start + col] == selected,
                        onTap: onSelected,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

/// One preview: a mini screen in [look]'s colours, with its name under it.
class _LookPreview extends StatelessWidget {
  const _LookPreview({
    required this.look,
    required this.selected,
    required this.onTap,
  });

  final AuroraLook look;
  final bool selected;
  final ValueChanged<AuroraLook> onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AuroraColors p = look.colors(Theme.of(context).brightness);

    // The ring and the name use the page's own colours, as in the design:
    // only the mini screen takes the look's colours.
    final List<BoxShadow> ring = selected
        ? <BoxShadow>[
            BoxShadow(color: c.ink, spreadRadius: 6),
            BoxShadow(color: c.card, spreadRadius: 3),
          ]
        : <BoxShadow>[BoxShadow(color: c.track, spreadRadius: 1)];

    return AuroraPressable(
      semanticLabel: look.name,
      selected: selected,
      onTap: () => onTap(look),
      // The ring sits 6 px outside the mini screen, in the space between them.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 92,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.ground,
                borderRadius: BorderRadius.circular(20),
                boxShadow: ring,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 10,
                ),
                child: SizedBox(
                  height: 72,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 10,
                      ),
                      child: _MiniScreen(colors: p),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            look.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.text.body15.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? c.ink : c.mute,
            ),
          ),
        ],
      ),
    );
  }
}

/// The lines and the pill and accent dot drawn inside a preview.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({required this.colors});

  final AuroraColors colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Line(width: 0.72, height: 7, color: colors.ink),
        const SizedBox(height: 6),
        _Line(width: 0.46, height: 5, color: colors.mute3),
        const SizedBox(height: 12),
        // The pill takes the room left, so a narrow preview never overflows.
        Row(
          children: <Widget>[
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 36,
                  height: 20,
                  decoration: BoxDecoration(
                    color: colors.pill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A rounded bar, [width] of the space it is given.
class _Line extends StatelessWidget {
  const _Line({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: width,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
  }
}
