import 'package:material_ui/material_ui.dart';

import '../aurora_motion.dart';
import '../aurora_theme.dart';
import 'pressable.dart';

/// The design's pill switch with a 48 px touch target.
class AuroraSwitch extends StatelessWidget {
  const AuroraSwitch({
    super.key,
    required this.value,
    required this.semanticLabel,
    this.onChanged,
  });

  final bool value;
  final String semanticLabel;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Duration duration = AuroraMotion.maybe(
      context,
      const Duration(milliseconds: 200),
    );
    final bool enabled = onChanged != null;

    return AuroraPressable(
      onTap: enabled ? () => onChanged!(!value) : null,
      enabled: enabled,
      button: false,
      semanticLabel: semanticLabel,
      toggled: value,
      excludeSemantics: true,
      child: SizedBox(
        width: 60,
        height: 48,
        child: Center(
          child: AnimatedContainer(
            duration: duration,
            width: 56,
            height: 34,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: enabled ? (value ? c.actionBlue : c.switchOff) : c.track,
              borderRadius: BorderRadius.circular(theme.radii.r999),
            ),
            child: AnimatedAlign(
              duration: duration,
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: enabled ? c.white : c.mute2,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
