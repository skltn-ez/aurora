/// The `Remind me this early` picker shared by the task and event sheets:
/// preset leads plus a custom span with a "Rings at" hint.
library;

import 'package:aurora/data/data.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// Reminder lead choices in minutes before the item.
const List<int> kReminderLeads = <int>[0, 10, 30, 60];

String reminderLeadLabel(int minutes) {
  if (minutes == 0) return 'On time';
  if (minutes < 60) return '$minutes min';
  final int hours = minutes ~/ 60;
  return '$hours hour${hours == 1 ? '' : 's'}';
}

/// Preset span units for a custom lead, in minutes.
const List<(int, String)> _leadUnits = <(int, String)>[
  (1, 'Minutes'),
  (60, 'Hours'),
  (1440, 'Days'),
];

int _unitOf(int minutes) {
  if (minutes > 0 && minutes % 1440 == 0) return 1440;
  if (minutes > 0 && minutes % 60 == 0) return 60;
  return 1;
}

/// `Rings at 6:30 am, 1 day before` style hint for a lead.
String leadRingsText(int leadMinutes, int? startMinutes) {
  if (startMinutes == null) return '';
  final int rings = (startMinutes - leadMinutes) % 1440;
  final int day = ((startMinutes - leadMinutes) / 1440).floor();
  final String when = clockText(rings);
  if (day == 0) return 'Rings at $when';
  if (day == -1) return 'Rings at $when the day before';
  return 'Rings at $when, ${-day} days before';
}

/// Preset pills plus a custom span. [startMinutes] is the item's start,
/// used only for the "Rings at" hint.
class ReminderLeadPicker extends StatefulWidget {
  const ReminderLeadPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.startMinutes,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int? startMinutes;

  @override
  State<ReminderLeadPicker> createState() => _ReminderLeadPickerState();
}

class _ReminderLeadPickerState extends State<ReminderLeadPicker> {
  TextEditingController? _countCtl;
  TextEditingController get _count =>
      _countCtl ??= TextEditingController(text: '45');
  int _unit = 1;
  bool _custom = false;

  @override
  void initState() {
    super.initState();
    _syncFromValue();
  }

  @override
  void didUpdateWidget(covariant ReminderLeadPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _syncFromValue();
  }

  void _syncFromValue() {
    final bool preset = kReminderLeads.contains(widget.value);
    _custom = !preset;
    _unit = _unitOf(widget.value == 0 ? 60 : widget.value);
    _countCtl?.dispose();
    _countCtl = TextEditingController(
      text: _custom ? '${widget.value ~/ _unit}' : '45',
    );
  }

  void _applyCustom() {
    final int n = int.tryParse(_count.text.trim()) ?? 0;
    if (n <= 0) return;
    widget.onChanged(n * _unit);
  }

  @override
  void dispose() {
    _countCtl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<AuroraSegmentedOption<int>> options =
        <AuroraSegmentedOption<int>>[
          for (final int m in kReminderLeads)
            AuroraSegmentedOption<int>(
              value: m,
              label: reminderLeadLabel(m),
              semanticLabel: m == 0
                  ? 'Remind on time'
                  : 'Remind $m minutes before',
            ),
          AuroraSegmentedOption<int>(
            value: -1,
            label: 'Custom',
            semanticLabel: 'Custom reminder time',
          ),
        ];
    final int selected = _custom ? -1 : widget.value;

    Widget chip({
      required bool on,
      required String label,
      required String semantic,
      required VoidCallback onTap,
    }) {
      return AuroraPressable(
        onTap: onTap,
        semanticLabel: semantic,
        toggled: on,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: on ? c.pill : c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r22),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Text(
                  label,
                  style: theme.text.button15.copyWith(
                    color: on ? c.onpill : c.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final AuroraSegmentedOption<int> o in options)
              chip(
                on: o.value == selected,
                label: o.label,
                semantic: o.semanticLabel ?? o.label,
                onTap: () {
                  if (o.value == -1) {
                    setState(() => _custom = true);
                    if (kReminderLeads.contains(widget.value)) {
                      _applyCustom();
                    }
                  } else {
                    setState(() => _custom = false);
                    widget.onChanged(o.value);
                  }
                },
              ),
          ],
        ),
        if (_custom) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              SizedBox(
                width: 68,
                child: AuroraTextField(
                  controller: _count,
                  hintText: '45',
                  semanticLabel: 'How long before',
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  minHeight: 44,
                  onChanged: (_) => _applyCustom(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AuroraSegmentedOptions<int>(
                  options: <AuroraSegmentedOption<int>>[
                    for (final (int u, String l) in _leadUnits)
                      AuroraSegmentedOption<int>(value: u, label: l),
                  ],
                  selected: _unit,
                  onSelected: (int u) {
                    setState(() => _unit = u);
                    _applyCustom();
                  },
                  wrap: true,
                ),
              ),
            ],
          ),
          Builder(
            builder: (BuildContext context) {
              final String says = leadRingsText(
                widget.value,
                widget.startMinutes,
              );
              if (says.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  says,
                  style: theme.text.body15.copyWith(color: c.mute),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
