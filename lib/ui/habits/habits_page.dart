/// The Habits page: every habit with its streak and current-week strip, plus
/// the round quick-tap button and the "New habit" action.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_form.dart';
import 'habit_providers.dart';
import 'habit_sheet.dart';
import 'habit_toast.dart';
import 'habit_view.dart';

/// All habits, oldest first. Leaves no room for the dock: this is a pushed
/// page, not a tab.
class HabitsPage extends ConsumerWidget {
  const HabitsPage({super.key, this.onBack});

  /// Back to Today. When null the back button is hidden.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AsyncValue<List<HabitVm>> habits = ref.watch(habitViewsProvider);

    ref.listen<AsyncValue<List<HabitVm>>>(habitViewsProvider, (
      AsyncValue<List<HabitVm>>? _,
      AsyncValue<List<HabitVm>> next,
    ) {
      if (next.hasError) {
        final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
          context,
        );
        if (messenger != null) {
          showHabitToast(
            messenger,
            "Couldn't load your habits. Try again.",
            laptop: LaptopLayout.of(context),
          );
        }
      }
    });

    if (LaptopLayout.of(context)) {
      return Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 20, 18),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: AuroraScriptTitle(
                    'Habits',
                    style: theme.text.script34,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _HabitList(habits: habits, laptop: true)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AuroraPillButton(
                label: 'New habit',
                minHeight: 56,
                padding: const EdgeInsets.symmetric(horizontal: 36),
                onPressed: () => showHabitForm(context),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: <Widget>[
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: <Widget>[
                if (onBack != null) _BackButton(onPressed: onBack!),
                if (onBack != null) const SizedBox(width: 12),
                Expanded(
                  child: AuroraScriptTitle(
                    'Habits',
                    style: theme.text.script34,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _HabitList(habits: habits)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          child: AuroraPillButton(
            label: 'New habit',
            expanded: true,
            onPressed: () => showHabitForm(context),
          ),
        ),
      ],
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return Semantics(
      button: true,
      label: 'Back to Today',
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: theme.card, shape: BoxShape.circle),
          child: Icon(Icons.chevron_left, size: 22, color: theme.ink),
        ),
      ),
    );
  }
}

class _HabitList extends ConsumerWidget {
  const _HabitList({required this.habits, this.laptop = false});

  final AsyncValue<List<HabitVm>> habits;
  final bool laptop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (habits.hasError) {
      if (laptop) {
        return AuroraLaptopScroll(
          sections: const <AuroraColumnSection>[
            AuroraColumnSection(
              AuroraEmptyState(
                title: "Couldn't load your habits",
                message: 'Nothing was changed. Try again in a moment.',
              ),
            ),
          ],
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: const <Widget>[
          AuroraEmptyState(
            title: "Couldn't load your habits",
            message: 'Nothing was changed. Try again in a moment.',
          ),
        ],
      );
    }
    final List<HabitVm>? list = habits.value;
    if (list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (list.isEmpty) {
      if (laptop) {
        return AuroraLaptopScroll(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(
              Text(
                'Start with one small thing you want to do most days.',
                style: AuroraTheme.of(context).text.title18
                    .copyWith(color: AuroraTheme.of(context).mid),
              ),
            ),
          ],
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        children: <Widget>[
          Text(
            'Start with one small thing you want to do most days.',
            style: AuroraTheme.of(context).text.title18
                .copyWith(color: AuroraTheme.of(context).mid),
          ),
        ],
      );
    }
    if (laptop) {
      return AuroraLaptopScroll(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        sections: <AuroraColumnSection>[
          for (final HabitVm vm in list)
            AuroraColumnSection(
              HabitCard(
                vm: vm,
                onOpen: () => showHabitSheet(context, vm.id),
                onTap: () => habitTap(context, ref, vm),
              ),
            ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int i) {
        final HabitVm vm = list[i];
        return HabitCard(
          vm: vm,
          onOpen: () => showHabitSheet(context, vm.id),
          onTap: () => habitTap(context, ref, vm),
        );
      },
    );
  }
}

/// One habit row on the Habits page: name and today's value, streak text and
/// the seven-day strip on the left, the round quick-tap button on the right.
class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.vm,
    required this.onOpen,
    required this.onTap,
  });

  final HabitVm vm;
  final VoidCallback onOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r24),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: AuroraPressable(
              onTap: onOpen,
              semanticLabel: '${vm.name}, ${vm.valueText}. Details',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // Name and value share a line while they fit; a long name
                  // takes the full width and the value moves under it.
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: <Widget>[
                      Text(
                        vm.name,
                        style: theme.text.input17Semi.copyWith(color: c.ink),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        vm.valueText,
                        style: theme.text.body15.copyWith(
                          color: vm.overLimit ? c.red : c.mute,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  if (vm.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        vm.note!,
                        style: theme.text.body15.copyWith(color: c.mute),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 10),
                    child: Text(
                      vm.streakText,
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                  ),
                  WeekStrip(cells: vm.weekCells),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _HabitActionButton(vm: vm, onTap: onTap),
        ],
      ),
    );
  }
}

/// The round button on a habit card or deck card: a check when done, a chevron
/// for routines, plus for counters, a check outline for check habits.
class _HabitActionButton extends StatelessWidget {
  const _HabitActionButton({required this.vm, required this.onTap});

  final HabitVm vm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final IconData icon;
    if (vm.full) {
      icon = Icons.check;
    } else if (vm.sheetFirst) {
      icon = Icons.chevron_right;
    } else if (vm.isCount) {
      icon = Icons.add;
    } else {
      icon = Icons.check;
    }
    return Semantics(
      container: true,
      button: true,
      label: habitTapLabel(vm),
      onTap: onTap,
      // The label and the tap belong to the node above; without this a second,
      // nameless button is announced.
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: vm.full ? c.green : c.soft,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 22, color: vm.full ? c.white : c.ink),
        ),
      ),
    );
  }
}

/// The seven weekday-letter cells of the current week, shared by the Habits
/// page card and reused by the habit sheet's month grid pieces.
class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.cells});

  final List<HabitDayView> cells;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final HabitDayView cell in cells)
          Expanded(child: _DayCell(day: cell, compact: true)),
      ],
    );
  }
}

/// One day cell: a weekday letter (compact) or a coloured square (grid),
/// with the design's fill, ink and ring rules.
class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, this.compact = false});

  final HabitDayView day;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Color background = day.filled ? c.green : Colors.transparent;
    final Color foreground = day.filled
        ? c.white
        : day.muted
        ? c.mute3
        : c.ink;
    final Border? border = switch (day.ring) {
      HabitRing.today => Border.all(color: c.ink, width: 2),
      HabitRing.missed => Border.all(color: c.line, width: 1.5),
      HabitRing.none => null,
    };
    return Container(
      height: compact ? 28 : 20,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(compact ? 10 : 7),
        border: border,
      ),
      alignment: Alignment.center,
      child: compact
          ? Text(
              habitWeekLetters[day.weekday],
              style: theme.text.body14Semi.copyWith(color: foreground),
            )
          : null,
    );
  }
}
