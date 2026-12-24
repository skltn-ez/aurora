/// Settings > Use on your computer: the switch, the address and code a
/// browser on the same Wi-Fi uses, and the computers that may open Aurora
/// live on this phone's database.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../link/link_ports.dart';
import '../../platform/computer_service/computer_service.dart';
import '../../platform/reminders/reminders.dart' show NotificationAccess;
import '../shared/shared.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// "482 913" from the link's six digits.
String formatLinkCode(String code) {
  final String digits = code.replaceAll(RegExp(r'\D'), '');
  if (digits.length <= 3) return digits;
  return '${digits.substring(0, 3)} ${digits.substring(3)}';
}

/// "4 8 2 9 1 3", so a screen reader says each digit.
String spokenLinkCode(String code) =>
    code.replaceAll(RegExp(r'\D'), '').split('').join(' ');

class ComputerPane extends ConsumerStatefulWidget {
  const ComputerPane({super.key, required this.v});

  final SettingsValues v;

  @override
  ConsumerState<ComputerPane> createState() => _ComputerPaneState();
}

class _ComputerPaneState extends ConsumerState<ComputerPane> {
  /// The design's "Add another computer": show the address and code again
  /// even while a computer is listed.
  bool _showHow = false;

  SettingsValues get _v => widget.v;

  Future<void> _turnOn() async {
    final ComputerLink? link = ref.read(computerLinkProvider);
    if (link == null) return;
    setState(() => _showHow = false);
    try {
      final RemindersPort reminders = ref.read(remindersPortProvider);
      final NotificationAccess access =
          ref.read(notificationAccessProvider).value ??
          await reminders.notificationAccess();
      if (access == NotificationAccess.denied ||
          access == NotificationAccess.unknown) {
        await reminders.requestNotifications();
        if (mounted) ref.invalidate(notificationAccessProvider);
      }
    } catch (_) {
      // The link still works without notifications.
    }
    try {
      await link.turnOn();
    } catch (_) {
      // The link's own state reports the problem; never crash the pane.
    }
  }

  Future<void> _turnOff() async {
    final ComputerLink? link = ref.read(computerLinkProvider);
    if (link == null) return;
    setState(() => _showHow = false);
    try {
      await link.turnOff();
    } catch (_) {
      // The link's own state reports the problem.
    }
  }

  Future<void> _copy(String address) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await Clipboard.setData(ClipboardData(text: address));
    } catch (_) {
      // Still give the same confirmation: the address is on screen to type.
    }
    if (messenger != null) showSettingsToast(messenger, 'Address copied');
  }

  Future<void> _remove(LinkedComputer computer) async {
    final ComputerLink? link = ref.read(computerLinkProvider);
    if (link == null) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await link.remove(computer.id);
      if (messenger != null) {
        showSettingsToast(messenger, '${computer.name} removed');
      }
    } catch (_) {
      // Leave the list as it is.
    }
  }

  @override
  Widget build(BuildContext context) {
    final ComputerLink? link = ref.watch(computerLinkProvider);
    final ComputerLinkState state =
        ref.watch(computerLinkStateProvider).value ??
        link?.state ??
        const ComputerLinkState();
    final bool active = link != null && (state.on || state.starting);
    final NotificationAccess? access = ref
        .watch(notificationAccessProvider)
        .value;
    final bool notificationsOff =
        access == NotificationAccess.denied ||
        access == NotificationAccess.permanentlyDenied;

    return ValueListenableBuilder<bool>(
      valueListenable: computerServiceFailed,
      builder: (BuildContext context, bool serviceFailed, Widget? _) {
        final bool isProblem =
            serviceFailed ||
            state.problem == LinkProblem.portTaken ||
            state.problem == LinkProblem.failed;
        final bool waitingForCode =
            state.starting || state.address == null || state.code == null;
        final bool showConnected = active && state.computers.isNotEmpty;
        final bool showHow =
            active &&
            !isProblem &&
            state.problem != LinkProblem.noWifi &&
            !waitingForCode &&
            (state.computers.isEmpty || _showHow);
        final bool showHowButton = showConnected && !_showHow;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SettingsRowsCard(
              children: <Widget>[
                SettingsSwitchRow(
                  label: 'Use on your computer',
                  sub: active ? 'On your Wi-Fi' : '',
                  value: active,
                  onChanged: link == null
                      ? null
                      : (bool on) => on ? _turnOn() : _turnOff(),
                ),
                if (active)
                  SettingsSwitchRow(
                    label: 'Turn off by itself',
                    sub: 'After an hour with no computer connected',
                    value: _v.boolOf(
                      SettingKeys.computerLinkIdleOff,
                      fallback: true,
                    ),
                    onChanged: (bool on) =>
                        _v.setBool(SettingKeys.computerLinkIdleOff, on),
                  ),
              ],
            ),
            if (isProblem) ...<Widget>[
              const SizedBox(height: 14),
              const _MessageCard("That didn't work. Turn it off and on again."),
            ] else if (active) ...<Widget>[
              if (showConnected) ...<Widget>[
                const SizedBox(height: 14),
                _ConnectedCard(
                  computers: state.computers,
                  showAdd: showHowButton,
                  onAdd: () => setState(() => _showHow = true),
                  onRemove: _remove,
                ),
              ],
              if (state.problem == LinkProblem.noWifi) ...<Widget>[
                const SizedBox(height: 14),
                const _MessageCard('Connect this phone to Wi-Fi first.'),
              ] else if (waitingForCode) ...<Widget>[
                const SizedBox(height: 14),
                const _MessageCard('Getting ready'),
              ] else if (showHow) ...<Widget>[
                const SizedBox(height: 14),
                _HowCard(
                  address: state.address!,
                  code: state.code!,
                  onCopy: () => _copy(state.address!),
                ),
              ],
            ],
            if (active && notificationsOff) ...<Widget>[
              const SizedBox(height: 14),
              settingsPaneNote(
                "Notifications are off, so you won't see that it's on.",
              ),
            ],
            const SizedBox(height: 14),
            settingsPaneNote(
              active
                  ? 'Your computer talks straight to this phone, with no cloud '
                        'in between. It never sees your AI keys. Use it only on '
                        'Wi-Fi you trust.'
                  : 'Open Aurora in a browser on the same Wi-Fi. Changes on '
                        'either one show up on both.',
            ),
          ],
        );
      },
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Text(text, style: theme.text.button17.copyWith(color: theme.ink)),
    );
  }
}

class _ConnectedCard extends StatelessWidget {
  const _ConnectedCard({
    required this.computers,
    required this.showAdd,
    required this.onAdd,
    required this.onRemove,
  });

  final List<LinkedComputer> computers;
  final bool showAdd;
  final VoidCallback onAdd;
  final ValueChanged<LinkedComputer> onRemove;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('Connected', style: theme.text.title18.copyWith(color: c.ink)),
          const SizedBox(height: 4),
          for (final LinkedComputer computer in computers)
            _ComputerRow(computer: computer, onRemove: onRemove),
          if (showAdd) ...<Widget>[
            const SizedBox(height: 8),
            AuroraPressable(
              onTap: onAdd,
              semanticLabel: 'Add another computer',
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: c.soft,
                  borderRadius: BorderRadius.circular(theme.radii.r24),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Add another computer',
                  textAlign: TextAlign.center,
                  style: theme.text.button17.copyWith(color: c.ink),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ComputerRow extends StatelessWidget {
  const _ComputerRow({required this.computer, required this.onRemove});

  final LinkedComputer computer;
  final ValueChanged<LinkedComputer> onRemove;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget dot = ExcludeSemantics(
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: c.gtext, shape: BoxShape.circle),
      ),
    );
    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(computer.name, style: theme.text.button17.copyWith(color: c.ink)),
        Text(
          computer.open ? 'Open now' : 'Not open right now',
          style: theme.text.body15.copyWith(color: c.mute2),
        ),
      ],
    );
    final Widget remove = AuroraPressable(
      onTap: () => onRemove(computer),
      semanticLabel: 'Remove ${computer.name}',
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        child: Text(
          'Remove',
          style: theme.text.button17.copyWith(color: c.red),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: largeText
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(padding: const EdgeInsets.only(top: 7), child: dot),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        details,
                        Align(alignment: Alignment.centerLeft, child: remove),
                      ],
                    ),
                  ),
                ],
              )
            : Row(
                children: <Widget>[
                  dot,
                  const SizedBox(width: 12),
                  Expanded(child: details),
                  const SizedBox(width: 8),
                  remove,
                ],
              ),
      ),
    );
  }
}

class _HowCard extends StatelessWidget {
  const _HowCard({
    required this.address,
    required this.code,
    required this.onCopy,
  });

  final String address;
  final String code;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const _StepRow(
            number: '1',
            text: "Open this in your computer's browser",
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(theme.radii.r20),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      address,
                      style: theme.text.button17.copyWith(
                        fontSize: 20,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AuroraPressable(
                  onTap: onCopy,
                  semanticLabel: 'Copy address',
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    child: Text(
                      'Copy',
                      style: theme.text.button17.copyWith(color: c.link),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _StepRow(number: '2', text: 'Type this code there'),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            label: 'Code, ${spokenLinkCode(code)}',
            excludeSemantics: true,
            child: Container(
              key: const ValueKey<String>('computer-code'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: c.blue,
                borderRadius: BorderRadius.circular(theme.radii.r20),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatLinkCode(code),
                  maxLines: 1,
                  style: theme.text.button17.copyWith(
                    fontSize: 40,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    letterSpacing: 2,
                    color: c.ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              'A new code comes every 5 minutes, and after each use.',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(
              number,
              style: theme.text.body15Semi.copyWith(color: c.ink),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              text,
              style: theme.text.button17.copyWith(color: c.ink),
            ),
          ),
        ),
      ],
    );
  }
}
