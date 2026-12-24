/// The habit bottom sheet: today's count stepper, routine steps, the check
/// button, streak and 28-day grid, plus Delete and Edit.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'habit_actions.dart';
import 'habit_form.dart';
import 'habit_providers.dart';
import 'habit_sheet_cards.dart';
import 'habit_toast.dart';
import 'habit_view.dart';

/// The quick tap on a habit card, tile or row button: routines and finished
/// counters open the sheet, check habits flip, counters add one step. Quick
/// taps never toast; a failed write does.
Future<void> habitTap(BuildContext context, WidgetRef ref, HabitVm vm) async {
  if (vm.opensSheet) {
    await showHabitSheet(context, vm.id);
    return;
  }
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool laptop = LaptopLayout.of(context);
  final HabitActions actions = ref.read(habitActionsProvider);
  try {
    if (vm.isCheck) {
      await actions.setChecked(vm.id, !vm.full);
    } else if (vm.isCount) {
      final HabitRepository repo = ref.read(habitRepositoryProvider);
      await actions.adjustCount(vm.id, vm.stepSize);
      await _sayOverLimit(repo, messenger, vm, vm.stepSize, laptop: laptop);
    }
  } catch (_) {
    showHabitToast(messenger, "Couldn't save that. Try again.", laptop: laptop);
  }
}

/// After a log, read the value it left behind and say so when a limit habit
/// is now over its goal. Lowering a count is never reported. [repo] is read
/// before the write, because the sheet may be closed by the time it ends.
Future<void> _sayOverLimit(
  HabitRepository repo,
  ScaffoldMessengerState messenger,
  HabitVm vm,
  int delta, {
  bool laptop = false,
}) async {
  if (!vm.isLimit || delta <= 0) return;
  final HabitEntry? entry = await repo.entryOn(vm.id, vm.today);
  final int value = entry?.value ?? 0;
  if (value <= vm.goal) return;
  showHabitToast(messenger, habitOverLimitMessage(vm, value), laptop: laptop);
}

/// The spoken label of the quick-tap button, as the design writes it.
String habitTapLabel(HabitVm vm) {
  final String suffix = vm.sheetFirst
      ? '. Open'
      : vm.isCount
      ? '. Add ${vm.stepSize}'
      : '. Mark';
  return '${vm.name}, ${vm.valueText}$suffix';
}

/// Opens the habit sheet for [habitId]. Works for every kind; count and
/// routine habits are the ones the design sheets.
Future<void> showHabitSheet(BuildContext context, String habitId) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Habit',
    builder: (BuildContext sheetContext) =>
        _HabitSheet(habitId: habitId, parentContext: context),
  );
}

class _HabitSheet extends ConsumerWidget {
  const _HabitSheet({required this.habitId, required this.parentContext});

  final String habitId;
  final BuildContext parentContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<HabitVm>> all = ref.watch(habitViewsProvider);
    final List<HabitVm>? list = all.value;
    HabitVm? vm;
    if (list != null) {
      for (final HabitVm v in list) {
        if (v.id == habitId) {
          vm = v;
          break;
        }
      }
    }

    if (all.hasError) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text("Couldn't load this habit. Try again."),
      );
    }
    if (list == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (vm == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('This habit is gone.'),
      );
    }
    return _HabitSheetBody(vm: vm, parentContext: parentContext);
  }
}

class _HabitSheetBody extends ConsumerWidget {
  const _HabitSheetBody({required this.vm, required this.parentContext});

  final HabitVm vm;
  final BuildContext parentContext;

  Future<void> _adjust(BuildContext context, WidgetRef ref, int delta) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    try {
      final HabitRepository repo = ref.read(habitRepositoryProvider);
      await ref.read(habitActionsProvider).adjustCount(vm.id, delta);
      await _sayOverLimit(repo, messenger, vm, delta, laptop: laptop);
    } catch (_) {
      showHabitToast(
        messenger,
        "Couldn't save that. Try again.",
        laptop: laptop,
      );
    }
  }

  Future<void> _toggleStep(BuildContext context, WidgetRef ref, int pos) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    try {
      await ref.read(habitActionsProvider).toggleStep(vm.id, pos);
    } catch (_) {
      showHabitToast(
        messenger,
        "Couldn't save that. Try again.",
        laptop: laptop,
      );
    }
  }

  Future<void> _toggleCheck(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    try {
      await ref.read(habitActionsProvider).setChecked(vm.id, !vm.full);
    } catch (_) {
      showHabitToast(
        messenger,
        "Couldn't save that. Try again.",
        laptop: laptop,
      );
    }
  }

  void _delete(BuildContext context, WidgetRef ref) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final HabitActions actions = ref.read(habitActionsProvider);
    trackedHabitWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => actions.delete(vm.id),
      message: '${vm.name} deleted',
      failureMessage: "Couldn't delete ${vm.name}. Try again.",
      after: () => Navigator.of(context).maybePop(),
    );
  }

  void _edit(BuildContext context) {
    Navigator.of(context).maybePop();
    showHabitForm(parentContext, habitId: vm.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    vm.name,
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    vm.planText,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                  if (vm.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        vm.note!,
                        style: theme.text.body15.copyWith(color: c.mute),
                      ),
                    ),
                ],
              ),
            ),
            AuroraIconButton(
              icon: Icon(Icons.close, size: 18, color: c.ink),
              semanticLabel: 'Close',
              onPressed: () => Navigator.of(context).maybePop(),
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 18,
              visualSize: 44,
            ),
          ],
        ),
        if (vm.isAuto) _AutoCountBlock(vm: vm),
        if (vm.isCount && !vm.isAuto)
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Today',
                  style: theme.text.body16.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
              Flexible(
                child: AuroraStepper(
                  value: vm.valueText,
                  semanticLabel: 'today',
                  valueMinWidth: 124,
                  decreaseLabel: 'Less, today',
                  increaseLabel: 'More, today',
                  onDecrease: () => _adjust(context, ref, -vm.stepSize),
                  onIncrease: () => _adjust(context, ref, vm.stepSize),
                ),
              ),
            ],
          ),
        if (vm.isSteps)
          Column(
            children: <Widget>[
              for (int i = 0; i < vm.steps.length; i++)
                HabitStepRow(
                  body: vm.steps[i].body,
                  done: vm.doneSteps.contains(i),
                  onTap: () => _toggleStep(context, ref, i),
                ),
            ],
          ),
        if (vm.isCheck)
          AuroraPillButton(
            label: vm.full ? 'Mark as not done' : 'Mark as done',
            expanded: true,
            minHeight: 56,
            onPressed: () => _toggleCheck(context, ref),
          ),
        HabitStreakCard(vm: vm),
        Row(
          children: <Widget>[
            Expanded(
              flex: 1,
              child: AuroraPillButton(
                label: 'Delete',
                kind: AuroraPillButtonKind.danger,
                minHeight: 52,
                onPressed: () => _delete(context, ref),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: AuroraPillButton(
                label: 'Edit habit',
                kind: AuroraPillButtonKind.soft,
                minHeight: 52,
                onPressed: () => _edit(context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The count block for a phone-counted habit: today's total, the progress
/// bar and the note that the phone keeps it. There is no stepper — taps
/// must never overwrite what the counter recorded.
class _AutoCountBlock extends StatelessWidget {
  const _AutoCountBlock({required this.vm});

  final HabitVm vm;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Flexible(
              child: Text(
                vm.valueText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.text.body16.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Counted by your phone',
                textAlign: TextAlign.right,
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          ],
        ),
        SizedBox(
          height: 12,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              color: c.track,
              child: FractionallySizedBox(
                widthFactor: vm.share.clamp(0.0, 1.0),
                alignment: Alignment.centerLeft,
                child: Container(color: c.green),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
