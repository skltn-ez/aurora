/// The new/edit habit sheet: name, tracking kind, daily goal and unit,
/// ordered routine steps, repeat days and reminder time.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'habit_actions.dart';
import 'habit_form_fields.dart';
import 'habit_providers.dart';
import 'habit_toast.dart';
import 'habit_view.dart';

/// Opens the habit form. With [habitId] it edits that habit, otherwise it
/// creates a new one (the design's "New habit" / "Edit habit" sheet).
Future<void> showHabitForm(BuildContext context, {String? habitId}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: habitId == null ? 'New habit' : 'Edit habit',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) => Consumer(
      builder: (BuildContext context, WidgetRef ref, Widget? _) {
        if (habitId == null) {
          return const _HabitForm(editing: null);
        }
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
        return _HabitForm(key: ValueKey<String>('edit-${vm.id}'), editing: vm);
      },
    ),
  );
}

/// The form's tracking kinds, in the design's order.
const List<({String id, String label})> _habitKinds =
    <({String id, String label})>[
      (id: 'check', label: 'Check off'),
      (id: 'count', label: 'Count'),
      (id: 'steps', label: 'Routine'),
    ];

class _HabitForm extends ConsumerStatefulWidget {
  const _HabitForm({super.key, required this.editing});

  /// The habit being edited, or null for a new one.
  final HabitVm? editing;

  @override
  ConsumerState<_HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends ConsumerState<_HabitForm> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late final List<TextEditingController> _steps;

  /// The saved position each loaded step came from, so today's ticks follow
  /// their step when it moves. Steps added in the form are not in here.
  final Map<TextEditingController, int> _stepsFrom =
      <TextEditingController, int>{};
  late String _kind;
  late int _goal;
  late String _unit;
  late Set<int> _days;
  late int? _remind;
  late bool _repeat;
  late int _every;
  late int _until;
  late bool _atMost;
  late bool _gapNudge;

  static const Set<int> _allDays = <int>{0, 1, 2, 3, 4, 5, 6};
  static const List<int> _everyChoices = <int>[
    15,
    30,
    45,
    60,
    120,
    180,
    240,
    360,
  ];

  @override
  void initState() {
    super.initState();
    final HabitVm? vm = widget.editing;
    _name = TextEditingController(text: vm?.name ?? '');
    _note = TextEditingController(text: vm?.habit.note ?? '');
    _kind = vm?.kind ?? 'check';
    _goal = vm?.goal ?? habitUnits['glasses']![1];
    _unit = vm?.unit ?? 'glasses';
    _atMost = vm?.habit.atMost ?? false;
    _gapNudge = vm?.habit.gapNudge ?? true;
    _days = vm == null ? Set<int>.of(_allDays) : Set<int>.of(vm.weekdays);
    _remind = vm?.habit.reminderMinutes;
    final repeat = cleanHabitRepeat(
      vm?.habit.reminderMinutes,
      vm?.habit.reminderEveryMinutes,
      vm?.habit.reminderUntilMinutes,
    );
    _repeat = repeat != null;
    _every = repeat?.every ?? 60;
    _until = repeat?.until ?? defaultHabitUntilMinutes;
    final List<HabitStep> saved = vm?.steps ?? const <HabitStep>[];
    _steps = <TextEditingController>[
      if (saved.isEmpty && _kind == 'steps') TextEditingController(),
      if (saved.isEmpty && _kind == 'steps') TextEditingController(),
    ];
    for (final HabitStep step in saved) {
      final TextEditingController field = TextEditingController(
        text: step.body,
      );
      _steps.add(field);
      _stepsFrom[field] = step.position;
    }
    if (_kind != 'steps' && _steps.isEmpty) {
      _steps.add(TextEditingController());
      _steps.add(TextEditingController());
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    for (final TextEditingController c in _steps) {
      c.dispose();
    }
    super.dispose();
  }

  int get _goalStep => habitUnits[_unit]?.first ?? 1;

  String get _cta {
    if (_name.text.trim().isEmpty) return 'Give it a name first';
    if (_days.isEmpty) return 'Pick at least one day';
    return widget.editing == null ? 'Add habit' : 'Save habit';
  }

  void _setKind(String kind) {
    setState(() {
      _kind = kind;
      if (kind == 'steps' && _steps.isEmpty) {
        _steps.add(TextEditingController());
        _steps.add(TextEditingController());
      }
    });
  }

  void _setAtMost(bool atMost) {
    setState(() => _atMost = atMost);
  }

  void _noteChanged(String text) {
    if (text.length <= habitNoteMaxLength) return;
    final String cut = text.substring(0, habitNoteMaxLength);
    _note.value = TextEditingValue(
      text: cut,
      selection: TextSelection.collapsed(offset: cut.length),
    );
  }

  void _goalDelta(int delta) {
    setState(() {
      _goal = (_goal + delta) < _goalStep ? _goalStep : _goal + delta;
    });
  }

  void _unitPicked(String unit) {
    setState(() {
      _unit = unit;
      _goal = habitUnits[unit]![1];
    });
  }

  void _addStep() {
    setState(() => _steps.add(TextEditingController()));
  }

  void _dropStep(int index) {
    setState(() {
      final TextEditingController field = _steps.removeAt(index);
      _stepsFrom.remove(field);
      field.dispose();
    });
  }

  void _moveStep(int from, int to) {
    setState(() => _steps.insert(to, _steps.removeAt(from)));
  }

  void _toggleDay(int day) {
    setState(() {
      if (!_days.remove(day)) _days.add(day);
    });
  }

  void _stepReminder(int delta) {
    setState(() {
      _remind = ((_remind ?? 0) + delta + 1440) % 1440;
    });
  }

  void _addTime() {
    setState(() {
      _remind = 8 * 60;
      _repeat = false;
    });
  }

  void _removeReminder() {
    setState(() {
      _remind = null;
      _repeat = false;
      _every = 60;
      _until = defaultHabitUntilMinutes;
    });
  }

  void _setRepeat(bool repeat) {
    if (repeat == _repeat) return;
    setState(() {
      _repeat = repeat;
      if (repeat) {
        // The time already picked stays the first one when it can repeat.
        if (cleanHabitRepeat(_remind, 60, defaultHabitUntilMinutes) == null) {
          _remind = defaultHabitFromMinutes;
        }
        _until = defaultHabitUntilMinutes;
        _every = 60;
      } else {
        _every = 60;
        _until = defaultHabitUntilMinutes;
      }
    });
  }

  void _stepFrom(int delta) {
    setState(() {
      final int current = _remind ?? defaultHabitFromMinutes;
      final int candidate = current + delta;
      if (candidate < 0 || candidate > 1439) return;
      if (cleanHabitRepeat(candidate, _every, _until) != null) {
        _remind = candidate;
      }
    });
  }

  void _stepUntil(int delta) {
    setState(() {
      final int candidate = _until + delta;
      if (candidate < 0 || candidate > 1439) return;
      if (cleanHabitRepeat(_remind, _every, candidate) != null) {
        _until = candidate;
      }
    });
  }

  void _stepEvery(int direction) {
    setState(() {
      int next = _every;
      if (direction > 0) {
        for (final int gap in _everyChoices) {
          if (gap > _every) {
            next = gap;
            break;
          }
        }
      } else {
        for (final int gap in _everyChoices.reversed) {
          if (gap < _every) {
            next = gap;
            break;
          }
        }
      }
      if (next != _every && cleanHabitRepeat(_remind, next, _until) != null) {
        _every = next;
      }
    });
  }

  Future<void> _save() async {
    final String name = _name.text.trim();
    if (name.isEmpty || _days.isEmpty) return;
    final List<TextEditingController> filled = _kind == 'steps'
        ? _steps
              .where((TextEditingController c) => c.text.trim().isNotEmpty)
              .toList()
        : const <TextEditingController>[];
    final List<String> steps = <String>[
      for (final TextEditingController c in filled) c.text.trim(),
    ];
    final List<int?> stepsFrom = <int?>[
      for (final TextEditingController c in filled) _stepsFrom[c],
    ];
    // A routine with no steps left is a plain check-off, as the design does.
    final String kind = _kind == 'steps' && steps.isEmpty ? 'check' : _kind;
    final repeat = _repeat && _remind != null
        ? cleanHabitRepeat(_remind, _every, _until)
        : null;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final HabitActions actions = ref.read(habitActionsProvider);
    final String zone = ref.read(appClockProvider).zoneName;
    await trackedHabitWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () async {
        if (widget.editing == null) {
          await actions.create(
            name: name,
            kind: kind,
            weekdays: _days,
            goal: kind == 'count' ? _goal : null,
            unit: kind == 'count' ? _unit : null,
            reminderMinutes: _remind,
            reminderEveryMinutes: repeat?.every,
            reminderUntilMinutes: repeat?.until,
            atMost: kind == 'count' && _atMost,
            note: _note.text,
            gapNudge: _gapNudge,
            steps: steps,
          );
        } else {
          final Habit updated = habitWithChanges(
            widget.editing!.habit,
            name: name,
            kind: kind,
            weekdays: _days,
            goal: kind == 'count' ? _goal : null,
            unit: kind == 'count' ? _unit : null,
            reminderMinutes: _remind,
            reminderEveryMinutes: repeat?.every,
            reminderUntilMinutes: repeat?.until,
            atMost: kind == 'count' && _atMost,
            note: _note.text,
            gapNudge: _gapNudge,
            zone: zone,
          );
          await actions.update(updated, steps: steps, stepsFrom: stepsFrom);
        }
      },
      message: widget.editing == null ? '$name added' : '$name saved',
      failureMessage: "Couldn't save the habit. Try again.",
      after: () => Navigator.of(context).maybePop(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraSheetBody(
      header: Row(
        children: <Widget>[
          Expanded(
            child: AuroraTextField(
              controller: _name,
              hintText: 'Name your habit',
              semanticLabel: 'Habit name',
              onChanged: (_) => setState(() {}),
              style: theme.text.input24Semi,
              filled: false,
              borderRadius: 8,
              minHeight: 44,
              padding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(width: 12),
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
      footer: AuroraPillButton(
        label: _cta,
        expanded: true,
        minHeight: 56,
        onPressed: _save,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: <Widget>[
              Text(
                'How you track it',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              AuroraSegmentedOptions<String>(
                options: _habitKinds
                    .map(
                      (({String id, String label}) k) =>
                          AuroraSegmentedOption<String>(
                            value: k.id,
                            label: k.label,
                          ),
                    )
                    .toList(),
                selected: _kind,
                onSelected: _setKind,
                // All three kinds must show without sideways scrolling,
                // so "Routine" is never cut off at 360 px.
                wrap: true,
              ),
            ],
          ),
          if (_kind == 'count')
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: <Widget>[
                AuroraSegmentedOptions<String>(
                  options: const <AuroraSegmentedOption<String>>[
                    AuroraSegmentedOption<String>(
                      value: 'atLeast',
                      label: 'At least',
                    ),
                    AuroraSegmentedOption<String>(
                      value: 'atMost',
                      label: 'At most',
                    ),
                  ],
                  selected: _atMost ? 'atMost' : 'atLeast',
                  onSelected: (String value) => _setAtMost(value == 'atMost'),
                  wrap: true,
                ),
                HabitGoalBlock(
                  goal: _goal,
                  unit: _unit,
                  step: _goalStep,
                  onGoalDelta: _goalDelta,
                  onUnit: _unitPicked,
                ),
              ],
            ),
          if (_kind == 'steps')
            HabitStepsEditor(
              steps: _steps,
              onAddStep: _addStep,
              onDropStep: _dropStep,
              onMoveStep: _moveStep,
            ),
          HabitNoteField(controller: _note, onChanged: _noteChanged),
          HabitDaysPicker(selected: _days, onToggle: _toggleDay),
          HabitReminderRow(
            reminder: _remind,
            repeating: _repeat,
            every: _every,
            until: _until,
            onAddTime: _addTime,
            onRemove: _removeReminder,
            onStepTime: _stepReminder,
            onOnce: () => _setRepeat(false),
            onRepeat: () => _setRepeat(true),
            onFromStep: _stepFrom,
            onUntilStep: _stepUntil,
            onEveryStep: _stepEvery,
          ),
          if (_repeat && _remind != null)
            HabitGapSwitch(
              value: _gapNudge,
              onChanged: (bool value) => setState(() => _gapNudge = value),
            ),
        ],
      ),
    );
  }
}
