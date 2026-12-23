/// The visible face of a deck card: progress fill, name, value, streak and
/// the round quick-tap button.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_sheet.dart';
import 'habit_view.dart';

/// Height of one deck card. It grows with the system text size, so the face
/// (name, value, streak) never overflows at 200% text.
double habitDeckCardHeight(BuildContext context) {
  final double scale = MediaQuery.textScalerOf(context).scale(1);
  return 128 * math.max(1, 1 + (scale - 1) * 0.6);
}

/// One habit's deck card contents.
class HabitDeckFace extends StatelessWidget {
  const HabitDeckFace({
    super.key,
    required this.vm,
    required this.onTap,
    required this.onOpen,
  });

  final HabitVm vm;
  final VoidCallback onTap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool full = vm.full;
    final Color ink = full ? c.white : c.ink;
    final Color valueInk = full
        ? c.white
        : vm.overLimit
        ? c.red
        : c.ink;
    final IconData icon = full
        ? Icons.check
        : vm.sheetFirst
        ? Icons.chevron_right
        : vm.isCount
        ? Icons.add
        : Icons.check;
    final Color mark = full ? c.gtext : c.ink;

    return Container(
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(theme.radii.r22),
        border: Border.all(color: c.card, width: 3),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return Stack(
            children: <Widget>[
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: vm.share),
                  duration: AuroraMotion.maybe(
                    context,
                    const Duration(milliseconds: 350),
                  ),
                  builder: (BuildContext context, double share, Widget? child) {
                    return SizedBox(
                      width: constraints.maxWidth * share,
                      child: child,
                    );
                  },
                  child: AnimatedContainer(
                    duration: AuroraMotion.maybe(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    color: full
                        ? c.green
                        : vm.overLimit
                        ? c.redsoft
                        : c.pale,
                  ),
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: '${vm.name}, ${vm.valueText}. Details',
                  onTap: onOpen,
                  child: GestureDetector(
                    onTap: onOpen,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 84, 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            vm.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.text.input21Semi.copyWith(color: ink),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                vm.valueText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.text.body16.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: valueInk,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  vm.streakText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.text.body15.copyWith(color: ink),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: 38,
                child: Semantics(
                  button: true,
                  label: habitTapLabel(vm),
                  onTap: onTap,
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    onTap: onTap,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: c.card,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 24, color: mark),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
