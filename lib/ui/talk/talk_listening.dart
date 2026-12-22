/// The listening bar on the Talk screen: moving bars that follow the voice
/// level, the words heard so far and a stop button.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// The listening bar: "Listening", bars that move with the voice level, the
/// words heard so far and a stop button.
class TalkListeningBar extends StatefulWidget {
  const TalkListeningBar({
    super.key,
    required this.level,
    required this.partial,
    required this.onStop,
  });

  /// Loudness 0 to 1 from [VoiceLevel].
  final double level;
  final String partial;
  final VoidCallback onStop;

  @override
  State<TalkListeningBar> createState() => _TalkListeningBarState();
}

class _TalkListeningBarState extends State<TalkListeningBar>
    with SingleTickerProviderStateMixin {
  static const List<double> _base = <double>[
    14,
    22,
    30,
    18,
    26,
    32,
    20,
    28,
    16,
    24,
    30,
    18,
    26,
    14,
  ];

  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The motion setting comes from the media query, which initState cannot
    // read yet, so the wave starts here, once.
    if (_started) return;
    _started = true;
    if (!AuroraMotion.reduced(context)) _wave.repeat();
  }

  bool _started = false;

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double level = widget.level.clamp(0.0, 1.0);
    return Semantics(
      liveRegion: true,
      label: 'Listening',
      child: Container(
        height: 60,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.only(left: 20, right: 8),
        decoration: BoxDecoration(
          color: c.bar,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          children: <Widget>[
            Text(
              'Listening',
              style: theme.text.body15Medium.copyWith(color: c.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedBuilder(
                animation: _wave,
                builder: (BuildContext context, Widget? child) {
                  return LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final int count = math.max(
                        4,
                        math.min(14, (box.maxWidth / 9).floor()),
                      );
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          for (int i = 0; i < count; i++) _bar(i, count, level),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            AuroraPressable(
              onTap: widget.onStop,
              semanticLabel: 'Stop listening',
              child: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFFFF),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0xFF000000),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(int i, int count, double level) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final double t = AuroraMotion.reduced(context) ? 0.5 : _wave.value;
    final double base = _base[i % _base.length];
    final double wave = 0.8 + 0.2 * math.sin(2 * math.pi * (t + i * 0.13));
    final double scale = 0.35 + 0.65 * level;
    final double height = math.min(32.0, base * scale * wave);
    return Container(
      width: 4,
      height: height,
      decoration: BoxDecoration(
        color: theme.colors.actionBlue,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
