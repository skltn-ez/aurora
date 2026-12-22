/// The Settings list widgets: one pane row (title, "now" subtitle,
/// chevron) and the "What I call you" name card.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'settings_values.dart';

/// The settings key holding the name the user asked to be called.
const String kUserNameSetting = SettingKeys.userName;

/// One row of the settings list: title, "now" subtitle, chevron.
class SettingsPaneRow extends StatelessWidget {
  const SettingsPaneRow({
    super.key,
    required this.title,
    required this.now,
    required this.onTap,
  });

  final String title;
  final String now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$title, $now',
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.text.button17.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(now, style: theme.text.body15.copyWith(color: c.mute2)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, size: 18, color: c.mute2),
          ],
        ),
      ),
    );
  }
}

/// The "What I call you" card on the settings list. Writes through to the
/// `userName` setting, debounced so a name is one change, not one per key.
class SettingsNameCard extends ConsumerStatefulWidget {
  const SettingsNameCard({super.key, required this.all, required this.v});

  final Map<String, Setting>? all;
  final SettingsValues v;

  @override
  ConsumerState<SettingsNameCard> createState() => _SettingsNameCardState();
}

class _SettingsNameCardState extends ConsumerState<SettingsNameCard> {
  late final TextEditingController _name = TextEditingController(
    text: widget.all?[kUserNameSetting]?.value ?? '',
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      widget.v.setString(kUserNameSetting, text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'What I call you',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          SizedBox(
            height: 40,
            child: TextField(
              controller: _name,
              onChanged: _onChanged,
              onSubmitted: (String t) =>
                  widget.v.setString(kUserNameSetting, t.trim()),
              style: theme.text.input21Semi.copyWith(color: c.ink),
              cursorColor: c.actionBlue,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Your name',
                hintStyle: theme.text.input21Semi.copyWith(color: c.mute),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
