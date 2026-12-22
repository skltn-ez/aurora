/// The field groups inside the habit form: daily goal and unit, ordered
/// routine steps, the weekday picks and the reminder row.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'habit_view.dart';

/// Daily goal stepper plus the unit choices for a count habit.
class HabitGoalBlock extends StatelessWidget {
  const HabitGoalBlock({
    super.key,
    required this.goal,
    required this.unit,
    required this.step,
    required this.onGoalDelta,
    required this.onUnit,
  });

  final int goal;
  final String unit;
  final int step;
  final ValueChanged<int> onGoalDelta;
  final ValueChanged<String> onUnit;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Daily goal',
                style: theme.text.body16.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            AuroraStepper(
              value: habitAmount(goal),
              semanticLabel: 'daily goal',
              valueMinWidth: 84,
              decreaseLabel: 'Less, daily goal',
              increaseLabel: 'More, daily goal',
              onDecrease: () => onGoalDelta(-step),
              onIncrease: () => onGoalDelta(step),
            ),
          ],
        ),
        AuroraSegmentedOptions<String>(
          options: habitUnits.keys
              .map(
                (String u) => AuroraSegmentedOption<String>(
                  value: u,
                  label: u[0].toUpperCase() + u.substring(1),
                ),
              )
              .toList(),
          selected: unit,
          onSelected: onUnit,
        ),
      ],
    );
  }
}

/// The ordered routine step fields with their remove buttons and "Add a
/// step" link.
class HabitStepsEditor extends StatelessWidget {
  const HabitStepsEditor({
    super.key,
    required this.steps,
    required this.onAddStep,
    required this.onDropStep,
  });

  final List<TextEditingController> steps;
  final VoidCallback onAddStep;
  final ValueChanged<int> onDropStep;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        for (int i = 0; i < steps.length; i++)
          Container(
            padding: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(theme.radii.r16),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      const SizedBox(width: 16),
                      Text(
                        '${i + 1}.',
                        style: theme.text.body16.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.mute,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AuroraTextField(
                          key: ValueKey<Object>(steps[i]),
                          controller: steps[i],
                          hintText: 'What comes next?',
                          semanticLabel: 'Step ${i + 1}',
                          style: theme.text.body16,
                          filled: false,
                          borderRadius: 6,
                          minHeight: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                      ),
                    ],
                  ),
                ),
                if (steps.length > 1)
                  Semantics(
                    button: true,
                    label: 'Remove step ${i + 1}',
                    child: GestureDetector(
                      onTap: () => onDropStep(i),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 44,
                        height: 46,
                        child: Center(
                          child: Icon(Icons.close, size: 16, color: c.mute3),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        AuroraPressable(
          onTap: onAddStep,
          semanticLabel: 'Add a step',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Add a step',
                  style: theme.text.link.copyWith(color: c.link),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Repeat on" with the seven weekday picks.
class HabitDaysPicker extends StatelessWidget {
  const HabitDaysPicker({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final Set<int> selected;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        Text('Repeat on', style: theme.text.body15.copyWith(color: c.mute)),
        Row(
          children: <Widget>[
            for (int i = 0; i < 7; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _HabitDayPick(
                  letter: habitWeekLetters[i],
                  name: habitWeekdayName(i),
                  selected: selected.contains(i),
                  onTap: () => onToggle(i),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// "Remind me" with either the time stepper or the "Add a time" pill.
class HabitReminderRow extends StatelessWidget {
  const HabitReminderRow({
    super.key,
    required this.reminder,
    required this.onAddTime,
    required this.onStep,
  });

  final int? reminder;
  final VoidCallback onAddTime;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int? remind = reminder;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            'Remind me',
            style: theme.text.body16.copyWith(
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
        ),
        if (remind != null)
          AuroraStepper(
            value: clockText(remind),
            semanticLabel: 'reminder time',
            valueMinWidth: 92,
            decreaseLabel: 'Less, reminder time',
            increaseLabel: 'More, reminder time',
            onDecrease: () => onStep(-15),
            onIncrease: () => onStep(15),
          )
        else
          AuroraPillButton(
            label: 'Add a time',
            kind: AuroraPillButtonKind.soft,
            minHeight: 44,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            onPressed: onAddTime,
          ),
      ],
    );
  }
}

/// One weekday pick in the "Repeat on" grid.
class _HabitDayPick extends StatelessWidget {
  const _HabitDayPick({
    required this.letter,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: name,
      toggled: selected,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: selected ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        alignment: Alignment.center,
        child: Text(
          letter,
          style: theme.text.body16.copyWith(
            fontWeight: FontWeight.w600,
            color: selected ? c.onpill : c.ink,
          ),
        ),
      ),
    );
  }
}
