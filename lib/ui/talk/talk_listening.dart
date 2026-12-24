/// The note line above the Talk box and the stop button that replaces the
/// microphone while listening.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

const String kTalkListening = 'Listening';
const String kTalkCheckWords = 'Check the words, then send.';
const String kTalkMissed = "I didn't catch that. Try again, or type it.";
const String kTalkStopLabel = 'Stop listening';

/// The word "Listening" with bars that follow the voice level, or the hint
/// that says what to do next.
class TalkNoteRow extends StatelessWidget {
  const TalkNoteRow({
    super.key,
    required this.text,
    required this.listening,
    required this.level,
  });

  final String text;
  final bool listening;

  /// Loudness 0 to 1 from [VoiceLevel].
  final double level;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      label: text,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: <Widget>[
              if (listening) ...<Widget>[
                TalkWaveBars(level: level),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    text,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Five small bars that move with the voice level. They stay still when
/// reduced motion is on.
class TalkWaveBars extends StatefulWidget {
  const TalkWaveBars({super.key, required this.level});

  final double level;

  @override
  State<TalkWaveBars> createState() => _TalkWaveBarsState();
}

class _TalkWaveBarsState extends State<TalkWaveBars>
    with SingleTickerProviderStateMixin {
  static const List<double> _base = <double>[12, 18, 10, 16, 8];

  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AuroraMotion.reduced(context)) _wave.repeat(reverse: true);
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    final double level = widget.level.clamp(0.0, 1.0);
    final bool reduced = AuroraMotion.reduced(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: 20,
        child: AnimatedBuilder(
          animation: _wave,
          builder: (BuildContext context, Widget? child) {
            final double t = reduced ? 0.5 : _wave.value;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (int i = 0; i < _base.length; i++)
                  Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                    child: Container(
                      width: 3,
                      height: _height(i, t, level),
                      decoration: BoxDecoration(
                        color: c.wave,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _height(int i, double t, double level) {
    final double wave = 0.8 + 0.2 * math.sin(math.pi * t + i * 0.7);
    final double scale = 0.5 + 0.5 * level;
    return math.max(3, math.min(20, _base[i] * wave * scale));
  }
}

/// The stop button that replaces the microphone while listening. Its ring
/// pulses slowly unless reduced motion is on.
class TalkStopButton extends StatefulWidget {
  const TalkStopButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<TalkStopButton> createState() => _TalkStopButtonState();
}

class _TalkStopButtonState extends State<TalkStopButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AuroraMotion.reduced(context)) _pulse.repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = AuroraTheme.of(context).colors;
    final bool reduced = AuroraMotion.reduced(context);
    return AuroraPressable(
      onTap: widget.onPressed,
      semanticLabel: kTalkStopLabel,
      child: SizedBox(
        width: 46,
        height: 46,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (BuildContext context, Widget? child) {
            final double t = reduced ? 0 : _pulse.value;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: c.accent,
                shape: BoxShape.circle,
                boxShadow: t == 0
                    ? null
                    : <BoxShadow>[
                        BoxShadow(
                          color: c.accent.withValues(alpha: 0.45 * (1 - t)),
                          spreadRadius: 12 * t,
                        ),
                      ],
              ),
              child: child,
            );
          },
          child: Center(
            child: Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                color: c.white,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
