/// The "Remind me this early" row: On time / 10 min / 30 min / 1 hour /
/// Custom, and when Custom is picked a number plus Minutes / Hours / Days.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'settings_rows.dart';

const List<(int, String)> _leadChoices = <(int, String)>[
  (0, 'On time'),
  (10, '10 min'),
  (30, '30 min'),
  (60, '1 hour'),
];

const List<(int, String, String)> _leadUnits = <(int, String, String)>[
  (1, 'Minutes', 'minute'),
  (60, 'Hours', 'hour'),
  (1440, 'Days', 'day'),
];

/// [minutes] is the stored lead time; a custom value is any other positive
/// minute count.
class SettingsLeadRow extends StatefulWidget {
  const SettingsLeadRow({
    super.key,
    required this.label,
    this.sub = '',
    required this.minutes,
    required this.onChanged,
  });

  final String label;
  final String sub;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  State<SettingsLeadRow> createState() => _SettingsLeadRowState();
}

class _SettingsLeadRowState extends State<SettingsLeadRow> {
  final TextEditingController _number = TextEditingController();

  /// The unit currently chosen for a custom value, in minutes per unit.
  int _unit = 1;

  bool get _isCustom =>
      !_leadChoices.any((c) => c.$1 == widget.minutes) && widget.minutes > 0;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant SettingsLeadRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minutes != widget.minutes) _sync();
  }

  /// Shows [minutes] in the custom number field when it is not one of the
  /// presets, choosing the largest unit that divides it.
  void _sync() {
    if (!_isCustom) return;
    int m = widget.minutes;
    int unit = 1;
    for (final (int u, _, _) in _leadUnits.reversed) {
      if (m % u == 0) {
        unit = u;
        m = m ~/ u;
        break;
      }
    }
    _unit = unit;
    final String text = m.toString();
    if (_number.text != text) _number.text = text;
  }

  void _saveCustom(String raw) {
    final String digits = raw
        .replaceAll(RegExp(r'\D'), '')
        .substring(0, raw.replaceAll(RegExp(r'\D'), '').length.clamp(0, 3));
    final int n = int.tryParse(digits) ?? 0;
    _number.value = TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
    if (n > 0) widget.onChanged(n * _unit);
  }

  void _pickUnit(int unit) {
    setState(() => _unit = unit);
    final int n = int.tryParse(_number.text) ?? 0;
    if (n > 0) widget.onChanged(n * unit);
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool custom = _isCustom;

    Widget pill(String label, bool on, VoidCallback pick, {String? aria}) {
      return AuroraPressable(
        onTap: pick,
        semanticLabel: aria ?? label,
        toggled: on,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: on ? c.pill : c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r22),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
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

    return SettingsRowFrame(
      label: widget.label,
      sub: widget.sub,
      below: <Widget>[
        // The scroll area reaches the card's edges; its padding keeps the
        // pills aligned with the text.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
          child: Row(
            children: <Widget>[
              for (int i = 0; i < _leadChoices.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                pill(
                  _leadChoices[i].$2,
                  !custom && widget.minutes == _leadChoices[i].$1,
                  () {
                    widget.onChanged(_leadChoices[i].$1);
                  },
                ),
              ],
              const SizedBox(width: 8),
              pill('Custom', custom, () {
                if (!custom) {
                  setState(() => _unit = 1);
                  _number.text = '45';
                  widget.onChanged(45);
                }
              }),
            ],
          ),
        ),
        if (custom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 68,
                  child: TextField(
                    controller: _number,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    maxLength: 3,
                    buildCounter: (
                      BuildContext context, {
                      required int currentLength,
                      required int? maxLength,
                      required bool isFocused,
                    }) => null,
                    onChanged: _saveCustom,
                    textAlign: TextAlign.center,
                    style: theme.text.input17Semi.copyWith(color: c.ink),
                    cursorColor: c.actionBlue,
                    decoration: InputDecoration(
                      isCollapsed: false,
                      counterText: '',
                      filled: true,
                      fillColor: c.soft,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(theme.radii.r16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                for (final (int unit, String label, _)
                    in _leadUnits) ...<Widget>[
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: pill(label, _unit == unit, () {
                        _pickUnit(unit);
                      }),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
