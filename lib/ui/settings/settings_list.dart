/// The Settings list widgets: the four groups, one pane row (icon, title,
/// "now" subtitle, dot, chevron) and the "What I call you" name card.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'settings_icons.dart';
import 'settings_values.dart';

/// The settings key holding the name the user asked to be called.
const String kUserNameSetting = SettingKeys.userName;

/// One group of the Settings list: a small heading and the rows under it.
class SettingsSection {
  const SettingsSection(this.title, this.paneIds);

  final String title;
  final List<String> paneIds;
}

/// The design's `SECTIONS`, in order.
const List<SettingsSection> settingsSections = <SettingsSection>[
  SettingsSection('You', <String>['goals', 'money', 'groups', 'mem']),
  SettingsSection('Aurora', <String>['keys', 'talk', 'suggestions']),
  SettingsSection('Phone', <String>['cal', 'reminders', 'today', 'web']),
  SettingsSection('App', <String>['log', 'upd', 'data']),
];

/// How a row's subtitle is drawn. [link] and [bad] are semibold, in the
/// theme's link or danger colour, with a dot after the words.
enum SettingsTone { normal, link, bad }

/// A row's "now" subtitle and its tone.
class SettingsNow {
  const SettingsNow(this.text, {this.tone = SettingsTone.normal});

  final String text;
  final SettingsTone tone;
}

/// A Settings group: a 15 px semibold mute heading above a 24-radius card
/// with 4 by 14 padding.
class SettingsSectionGroup extends StatelessWidget {
  const SettingsSectionGroup({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 20, bottom: 5),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.text.body15Semi.copyWith(color: c.mute, height: 1.3),
            ),
          ),
        ),
        AuroraCard(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 14),
          radius: theme.radii.r24,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ],
    );
  }
}

/// One row of the Settings list: a soft tile with a line icon, title, "now"
/// subtitle, an optional dot and a chevron.
class SettingsPaneRow extends StatelessWidget {
  const SettingsPaneRow({
    super.key,
    required this.title,
    required this.now,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final SettingsNow now;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final Color toneColor = switch (now.tone) {
      SettingsTone.normal => c.mute2,
      SettingsTone.link => c.link,
      SettingsTone.bad => c.red,
    };
    final FontWeight toneWeight = now.tone == SettingsTone.normal
        ? FontWeight.w400
        : FontWeight.w600;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$title, ${now.text}',
      child: Container(
        constraints: const BoxConstraints(minHeight: 53),
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.soft,
                borderRadius: BorderRadius.circular(theme.radii.r12),
              ),
              alignment: Alignment.center,
              child: SettingsIcon(path: icon, color: c.ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: c.ink,
                    ),
                  ),
                  Text(
                    now.text,
                    maxLines: largeText ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.body15.copyWith(
                      height: 1.3,
                      fontWeight: toneWeight,
                      color: toneColor,
                    ),
                  ),
                ],
              ),
            ),
            if (now.tone != SettingsTone.normal) ...<Widget>[
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: toneColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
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
/// Leaving the page saves a change that has not been written yet.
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
  final FocusNode _focus = FocusNode();
  late final SettingsRepository _repo;
  Timer? _debounce;
  String? _pending;

  @override
  void initState() {
    super.initState();
    // Read now: ref cannot be used while the widget is being disposed.
    _repo = ref.read(settingsRepositoryProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    final String? pending = _pending;
    _pending = null;
    if (pending != null) {
      unawaited(_repo.setString(kUserNameSetting, pending.trim()));
    }
    _focus.dispose();
    _name.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _pending = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _saveNow();
    });
  }

  void _saveNow() {
    _debounce?.cancel();
    _debounce = null;
    final String? pending = _pending;
    _pending = null;
    if (pending != null) {
      unawaited(_repo.setString(kUserNameSetting, pending.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 8, 18, 6),
      radius: theme.radii.r24,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _focus.requestFocus(),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'What I call you',
                    style: theme.text.body15.copyWith(
                      color: c.mute,
                      height: 1.2,
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 32),
                    child: TextField(
                      controller: _name,
                      focusNode: _focus,
                      onChanged: _onChanged,
                      onSubmitted: (String _) => _saveNow(),
                      style: theme.text.input21Semi.copyWith(
                        fontSize: 20,
                        color: c.ink,
                      ),
                      cursorColor: c.accent,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        hintText: 'Your name',
                        hintStyle: theme.text.input21Semi.copyWith(
                          fontSize: 20,
                          color: c.mute,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.edit, size: 20, color: c.mute2),
          ],
        ),
      ),
    );
  }
}
