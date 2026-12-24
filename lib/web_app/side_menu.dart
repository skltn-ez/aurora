/// The laptop menu on the left, with the page list and the sync box.
library;

import 'package:aurora/link/link_ports.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/settings/settings_icons.dart';
import '../ui/shared/shared.dart';
import 'web_buttons.dart';

/// The eight pages, in the design's order. Settings sits after a small gap.
final class WebNavItem {
  const WebNavItem(this.id, this.label, this.icon);

  final String id;
  final String label;
  final String icon;
}

final List<WebNavItem> webNavItems = <WebNavItem>[
  const WebNavItem('today', 'Today', 'M3 10l7-6.5L17 10M5 8.5V16.5h10V8.5'),
  WebNavItem('agenda', 'Calendar', settingsIconPaths['cal']!),
  const WebNavItem(
    'habits',
    'Habits',
    'M10 2.5a7.5 7.5 0 107.5 7.5M17.5 4.5L10 12l-2.5-2.5',
  ),
  const WebNavItem(
    'food',
    'Food',
    'M6 3v5a2 2 0 004 0V3M8 10v7M14 17v-6c-2-1-2-6 0-8z',
  ),
  WebNavItem('money', 'Money', settingsIconPaths['money']!),
  const WebNavItem(
    'wish',
    'Wishlist',
    'M10 16.5S3 12.5 3 7.8A3.8 3.8 0 0110 5.6a3.8 3.8 0 017 2.2c0 4.7-7 8.7-7 8.7z',
  ),
  const WebNavItem('insights', 'Insights', 'M4 16.5V11M10 16.5V4M16 16.5V8'),
  const WebNavItem(
    'settings',
    'Settings',
    'M3 6.5h7M15.5 6.5H17M3 13.5h1.5M10 13.5h7M12.7 4.3a2.2 2.2 0 100 4.4 '
        '2.2 2.2 0 000-4.4M7.3 11.3a2.2 2.2 0 100 4.4 2.2 2.2 0 000-4.4',
  ),
];

class SideMenu extends StatelessWidget {
  const SideMenu({
    super.key,
    required this.selected,
    required this.opened,
    required this.linked,
    required this.state,
    required this.onSelect,
    required this.onRetry,
    required this.onDisconnect,
    required this.compact,
  });

  final String selected;
  final Set<String> opened;
  final bool linked;
  final BrowserLinkState state;
  final ValueChanged<String> onSelect;
  final VoidCallback onRetry;
  final VoidCallback onDisconnect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      width: compact ? 72 : 216,
      height: double.infinity,
      color: c.card,
      padding: EdgeInsets.fromLTRB(12, 20, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (compact)
            const SizedBox(height: 12)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 0, 16),
              child: AuroraScriptTitle('Aurora', style: theme.text.script38),
            ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final WebNavItem item in webNavItems)
                    WebMenuRow(
                      label: item.label,
                      icon: item.icon,
                      selected: selected == item.id,
                      showLabel: !compact,
                      topGap: item.id == 'settings' ? 14 : 0,
                      enabled: linked || opened.contains(item.id),
                      onTap: () => onSelect(item.id),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SyncBox(
            linked: linked,
            state: state,
            onRetry: onRetry,
            onDisconnect: onDisconnect,
            compact: compact,
          ),
        ],
      ),
    );
  }
}

class _SyncBox extends StatelessWidget {
  const _SyncBox({
    required this.linked,
    required this.state,
    required this.onRetry,
    required this.onDisconnect,
    required this.compact,
  });

  final bool linked;
  final BrowserLinkState state;
  final VoidCallback onRetry;
  final VoidCallback onDisconnect;
  final bool compact;

  static String _clock(DateTime? at) {
    if (at == null) return '';
    final DateTime local = at.toLocal();
    final String h = local.hour.toString().padLeft(2, '0');
    final String m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String last = _clock(state.lastSynced);
    final String head = linked ? 'In sync' : 'Not in sync';
    final String sub = linked
        ? 'With your phone, on your Wi-Fi'
        : last.isEmpty
        ? 'With your phone, on your Wi-Fi'
        : 'Last synced $last';
    final String cta = linked
        ? 'Disconnect'
        : state.trying
        ? 'Trying…'
        : 'Try again';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (compact)
            Tooltip(
              message: head,
              child: Center(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: linked ? c.gtext : c.red,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            )
          else ...<Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: linked ? c.gtext : c.red,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    head,
                    style: theme.text.body15Semi.copyWith(color: c.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              style: theme.text.body15.copyWith(color: c.mute, height: 1.35),
            ),
          ],
          _SyncLinkButton(
            label: cta,
            onTap: linked ? onDisconnect : (state.trying ? null : onRetry),
            centered: compact,
          ),
        ],
      ),
    );
  }
}

class _SyncLinkButton extends StatefulWidget {
  const _SyncLinkButton({
    required this.label,
    required this.onTap,
    this.centered = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool centered;

  @override
  State<_SyncLinkButton> createState() => _SyncLinkButtonState();
}

class _SyncLinkButtonState extends State<_SyncLinkButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (bool value) => setState(() => _focused = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) widget.onTap!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: widget.centered
                ? Alignment.center
                : Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? c.accent : const Color(0x00000000),
                width: 2,
              ),
            ),
            child: Text(
              widget.label,
              style: theme.text.body15Semi.copyWith(
                color: enabled ? c.link : c.mute2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
