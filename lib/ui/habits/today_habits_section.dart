/// The habits block on Today: the stacked deck and the side-by-side row,
/// chosen by the `habitView` setting.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'habit_providers.dart';
import 'habit_sheet.dart';
import 'habit_toast.dart';
import 'habit_view.dart';
import 'today_habits_deck.dart';
import 'today_habits_row.dart';

/// The whole "Habits" section as it appears on Today, card and header
/// included. [onOpenAll] is the "See all" action.
///
/// TodayPage already wraps its `habitsSection` slot in the Habits card
/// chrome (title plus "See all"), so pass [TodayHabitsContent] there instead
/// of this widget.
class TodayHabitsSection extends StatelessWidget {
  const TodayHabitsSection({super.key, this.onOpenAll});

  /// Opens the Habits page.
  final VoidCallback? onOpenAll;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    'Habits',
                    style: theme.text.title18.copyWith(color: c.ink),
                  ),
                ),
              ),
              _seeAll(context),
            ],
          ),
          const SizedBox(height: 4),
          const TodayHabitsContent(),
        ],
      ),
    );
  }

  Widget _seeAll(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onOpenAll,
      semanticLabel: 'See all habits',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'See all',
              style: theme.text.button15.copyWith(color: c.link),
            ),
          ),
        ),
      ),
    );
  }
}

/// Just the habits content for TodayPage's `habitsSection` slot: the deck or
/// the row, or the empty line when nothing is planned today.
class TodayHabitsContent extends ConsumerWidget {
  const TodayHabitsContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String mode = ref.watch(habitViewModeProvider);
    final AsyncValue<List<HabitVm>> all = ref.watch(habitViewsProvider);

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

    if (all.hasError) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
        child: Text(
          "Couldn't load your habits.",
          style: theme.text.body16.copyWith(color: c.mute),
        ),
      );
    }
    final List<HabitVm>? list = all.value;
    if (list == null) {
      return SizedBox(
        height: mode == 'row' ? 96 : 192,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final List<HabitVm> due = list
        .where((HabitVm vm) => vm.plannedToday)
        .toList(growable: false);
    if (due.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
        child: Text(
          'No habits today. Try saying "read 10 pages every night".',
          style: theme.text.body16.copyWith(color: c.mute),
        ),
      );
    }

    void open(HabitVm vm) => showHabitSheet(context, vm.id);
    void tap(HabitVm vm) => habitTap(context, ref, vm);

    if (mode == 'row') {
      return TodayHabitRow(habits: due, onTap: tap);
    }
    return TodayHabitDeck(habits: due, onTap: tap, onOpen: open);
  }
}
