/// The field groups inside the habit form: daily goal and unit, ordered
/// routine steps, the weekday picks and the reminder row.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'habit_view.dart';

/// Every stepper in the habit form is given this width, so all minus buttons
/// share one x and all plus buttons share one x. Two 48 px button footprints
/// plus the value column.
const double _stepperValueWidth = 92;
const double _stepperWidth = _stepperValueWidth + 48 + 48;

/// Pins a stepper to the form's shared width, which also stops a long value
/// such as "10:30 pm" from widening the value column.
class _FormStepper extends StatelessWidget {
  const _FormStepper({required this.stepper});

  final Widget stepper;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: _stepperWidth, child: stepper);
  }
}

/// One control row inside a section: the label on the left, the control at
/// the right, wrapping cleanly at narrow widths and large text.
class _FormRow extends StatelessWidget {
  const _FormRow({required this.label, required this.control});

  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          Text(
            label,
            style: theme.text.body16.copyWith(
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          control,
        ],
      ),
    );
  }
}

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        _FormRow(
          label: 'Daily goal',
          control: _FormStepper(
            stepper: AuroraStepper(
              value: habitAmount(goal),
              semanticLabel: 'daily goal',
              valueMinWidth: _stepperValueWidth,
              decreaseLabel: 'Less, daily goal',
              increaseLabel: 'More, daily goal',
              onDecrease: () => onGoalDelta(-step),
              onIncrease: () => onGoalDelta(step),
            ),
          ),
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

/// The ordered routine step fields with their drag handles, remove buttons and
/// "Add a step" link.
class HabitStepsEditor extends StatefulWidget {
  const HabitStepsEditor({
    super.key,
    required this.steps,
    required this.onAddStep,
    required this.onDropStep,
    required this.onMoveStep,
  });

  final List<TextEditingController> steps;
  final VoidCallback onAddStep;
  final ValueChanged<int> onDropStep;

  /// Moves the step at `from` so that it ends up at index `to`.
  final void Function(int from, int to) onMoveStep;

  @override
  State<HabitStepsEditor> createState() => _HabitStepsEditorState();
}

class _HabitStepsEditorState extends State<HabitStepsEditor> {
  /// The list itself never scrolls, the sheet around it does, so a drag near
  /// the sheet's edge has to scroll the sheet.
  EdgeDraggingAutoScroller? _scroller;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ScrollableState? sheet = Scrollable.maybeOf(context);
    if (sheet == _scroller?.scrollable) return;
    _scroller?.stopAutoScroll();
    _scroller = sheet == null
        ? null
        : EdgeDraggingAutoScroller(sheet, velocityScalar: 30);
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    super.dispose();
  }

  void _dragStarted(int _) {
    _dragging = true;
    // An open keyboard would cover half the list.
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _dragEnded(int _) {
    _dragging = false;
    _scroller?.stopAutoScroll();
  }

  void _pointerMoved(PointerMoveEvent event) {
    if (!_dragging) return;
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromCenter(center: event.position, width: 1, height: 72),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<TextEditingController> steps = widget.steps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Listener(
          onPointerMove: _pointerMoved,
          child: ReorderableListView.builder(
            shrinkWrap: true,
            primary: false,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: steps.length,
            onReorderStart: _dragStarted,
            onReorderEnd: _dragEnded,
            onReorderItem: widget.onMoveStep,
            proxyDecorator: (Widget child, int _, Animation<double> lift) =>
                _LiftedStep(lift: lift, child: child),
            itemBuilder: (BuildContext context, int i) => Padding(
              key: ObjectKey(steps[i]),
              padding: const EdgeInsets.only(bottom: 8),
              child: _HabitStepField(
                controller: steps[i],
                index: i,
                onDrop: steps.length > 1 ? () => widget.onDropStep(i) : null,
              ),
            ),
          ),
        ),
        AuroraPressable(
          onTap: widget.onAddStep,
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

/// A step while it is being dragged: a soft shadow under the same field.
class _LiftedStep extends StatelessWidget {
  const _LiftedStep({required this.lift, required this.child});

  final Animation<double> lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AnimatedBuilder(
      animation: lift,
      builder: (BuildContext context, Widget? child) => Stack(
        children: <Widget>[
          // The item carries the 8 px gap below it, which casts no shadow.
          Positioned.fill(
            bottom: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(theme.radii.r16),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22 * lift.value),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
            ),
          ),
          child!,
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// One step: drag handle, number, text and remove button. A step on its own
/// (null [onDrop]) can be neither moved nor removed.
class _HabitStepField extends StatelessWidget {
  const _HabitStepField({
    required this.controller,
    required this.index,
    required this.onDrop,
  });

  final TextEditingController controller;
  final int index;
  final VoidCallback? onDrop;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      padding: const EdgeInsets.only(right: 2),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(theme.radii.r16),
      ),
      child: Row(
        children: <Widget>[
          if (onDrop == null)
            const SizedBox(width: 16)
          else
            ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: 'Drag to move step ${index + 1}',
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(
                    width: 44,
                    height: 46,
                    child: Center(
                      child: Icon(
                        Icons.drag_indicator,
                        size: 20,
                        color: c.mute3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // One width for every number, so the texts line up.
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MediaQuery.textScalerOf(context).scale(18),
            ),
            child: Text(
              '${index + 1}.',
              style: theme.text.body16.copyWith(
                fontWeight: FontWeight.w600,
                color: c.mute,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AuroraTextField(
              controller: controller,
              hintText: 'What comes next?',
              semanticLabel: 'Step ${index + 1}',
              style: theme.text.body16,
              filled: false,
              borderRadius: 6,
              minHeight: 46,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
          if (onDrop != null)
            Semantics(
              button: true,
              label: 'Remove step ${index + 1}',
              child: GestureDetector(
                onTap: onDrop,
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
    );
  }
}

/// The optional "Why or how" note: several lines, at most
/// [habitNoteMaxLength] characters.
class HabitNoteField extends StatelessWidget {
  const HabitNoteField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        Text(
          'Why or how',
          style: theme.text.body15.copyWith(color: theme.colors.mute),
        ),
        AuroraTextField(
          controller: controller,
          hintText: 'For example: cut my caffeine to 2 cups a day',
          semanticLabel: 'Why or how',
          onChanged: onChanged,
          maxLines: 3,
          minHeight: 56,
          style: theme.text.body16,
          borderRadius: theme.radii.r16,
        ),
      ],
    );
  }
}

/// The "Tell me about long gaps" switch for a habit that reminds more than
/// once a day.
class HabitGapSwitch extends StatelessWidget {
  const HabitGapSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          Text(
            'Tell me about long gaps',
            style: theme.text.body16.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colors.ink,
            ),
          ),
          AuroraSwitch(
            value: value,
            semanticLabel: 'Tell me about long gaps',
            onChanged: onChanged,
          ),
        ],
      ),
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

/// "Remind me" with either the time stepper or the "Add a time" pill, the
/// once/repeat choice, and the repeat steppers with the daily count.
class HabitReminderRow extends StatelessWidget {
  const HabitReminderRow({
    super.key,
    required this.reminder,
    required this.repeating,
    required this.every,
    required this.until,
    required this.onAddTime,
    required this.onRemove,
    required this.onStepTime,
    required this.onOnce,
    required this.onRepeat,
    required this.onFromStep,
    required this.onUntilStep,
    required this.onEveryStep,
  });

  final int? reminder;
  final bool repeating;
  final int every;
  final int until;
  final VoidCallback onAddTime;
  final VoidCallback onRemove;
  final ValueChanged<int> onStepTime;
  final VoidCallback onOnce;
  final VoidCallback onRepeat;
  final ValueChanged<int> onFromStep;
  final ValueChanged<int> onUntilStep;
  final ValueChanged<int> onEveryStep;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int? remind = reminder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // The heading shares the section label style and always carries the
            // way back out: "Add a time" when there is none, else "Remove".
            SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    Text(
                      'Remind me',
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                    if (remind == null)
                      AuroraPillButton(
                        label: 'Add a time',
                        kind: AuroraPillButtonKind.soft,
                        minHeight: 44,
                        onPressed: onAddTime,
                      )
                    else
                      _RemoveReminderButton(onRemove: onRemove),
                  ],
                ),
              ),
            ),
            if (remind != null)
              // The heading row is 44 px high for its link, so it brings its own
              // space below the words.
              AuroraSegmentedOptions<String>(
                options: const <AuroraSegmentedOption<String>>[
                  AuroraSegmentedOption<String>(value: 'once', label: 'Once'),
                  AuroraSegmentedOption<String>(
                    value: 'repeat',
                    label: 'Repeat',
                  ),
                ],
                selected: repeating ? 'repeat' : 'once',
                onSelected: (String value) {
                  if (value == 'repeat') {
                    onRepeat();
                  } else {
                    onOnce();
                  }
                },
                wrap: true,
              ),
          ],
        ),
        if (remind != null) ...<Widget>[
          if (!repeating)
            _FormRow(
              label: 'Time',
              control: _FormStepper(
                stepper: AuroraStepper(
                  value: clockText(remind),
                  semanticLabel: 'reminder time',
                  valueMinWidth: _stepperValueWidth,
                  decreaseLabel: 'Less, reminder time',
                  increaseLabel: 'More, reminder time',
                  onDecrease: () => onStepTime(-15),
                  onIncrease: () => onStepTime(15),
                ),
              ),
            ),
          if (repeating) ...<Widget>[
            _FormRow(
              label: 'From',
              control: _FormStepper(
                stepper: AuroraStepper(
                  value: clockText(remind),
                  semanticLabel: 'from time',
                  valueMinWidth: _stepperValueWidth,
                  decreaseLabel: 'Less, from time',
                  increaseLabel: 'More, from time',
                  onDecrease: () => onFromStep(-15),
                  onIncrease: () => onFromStep(15),
                ),
              ),
            ),
            _FormRow(
              label: 'Until',
              control: _FormStepper(
                stepper: AuroraStepper(
                  value: clockText(until),
                  semanticLabel: 'until time',
                  valueMinWidth: _stepperValueWidth,
                  decreaseLabel: 'Less, until time',
                  increaseLabel: 'More, until time',
                  onDecrease: () => onUntilStep(-15),
                  onIncrease: () => onUntilStep(15),
                ),
              ),
            ),
            _FormRow(
              label: 'Every',
              control: _FormStepper(
                stepper: AuroraStepper(
                  value: habitGapText(every),
                  semanticLabel: 'every',
                  valueMinWidth: _stepperValueWidth,
                  decreaseLabel: 'Less, every',
                  increaseLabel: 'More, every',
                  onDecrease: () => onEveryStep(-1),
                  onIncrease: () => onEveryStep(1),
                ),
              ),
            ),
            Text(
              _reminderCountText(remind, every, until),
              style: theme.text.body15.copyWith(color: c.mute),
            ),
          ],
        ],
      ],
    );
  }
}

String _reminderCountText(int from, int every, int until) {
  final int count = habitReminderTimes(from, every, until).length;
  return '$count ${count == 1 ? 'reminder' : 'reminders'} a day';
}

/// The "Remove" link at the right of the reminder heading. The word's right
/// edge lines up with the buttons and pills above it, so it carries no
/// padding on its right side while keeping a 44 px touch height.
class _RemoveReminderButton extends StatelessWidget {
  const _RemoveReminderButton({required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onRemove,
      semanticLabel: 'Remove reminder',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            'Remove',
            style: theme.text.button15.copyWith(color: c.link),
          ),
        ),
      ),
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
