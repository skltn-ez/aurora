/// Settings > Aurora online: the switch, the two lists of what does and
/// does not go online, the progress and problem cards, the address and the
/// signed-in browsers. It reads and writes only [OnlineAccount].
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_providers.dart';
import '../../../online/online_ports.dart';
import '../../shared/shared.dart';
import '../settings_rows.dart';
import '../settings_undo.dart';
import 'online_providers.dart';
import 'online_sheet.dart';
import 'online_text.dart';

class OnlinePane extends ConsumerStatefulWidget {
  const OnlinePane({super.key});

  @override
  ConsumerState<OnlinePane> createState() => _OnlinePaneState();
}

class _OnlinePaneState extends ConsumerState<OnlinePane> {
  List<OnlineDevice> _devices = const <OnlineDevice>[];
  bool _loadingDevices = false;
  OnlineStage? _loadedFor;

  void _loadDevices() {
    final OnlineAccount? account = ref.read(onlineAccountProvider);
    if (account == null || _loadingDevices) return;
    _loadingDevices = true;
    account
        .devices()
        .then((List<OnlineDevice> list) {
          if (!mounted) return;
          setState(() {
            _devices = list;
            _loadingDevices = false;
          });
        })
        .catchError((Object _) {
          if (!mounted) return;
          setState(() => _loadingDevices = false);
        });
  }

  Future<void> _copy(String address) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await Clipboard.setData(ClipboardData(text: address));
    } catch (_) {
      // The address stays on screen to type.
    }
    if (messenger != null) showSettingsToast(messenger, 'Address copied');
  }

  Future<void> _signOut(OnlineAccount account, OnlineDevice? device) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await account.signOutDevice(device?.id);
      if (!mounted) return;
      _loadDevices();
      if (messenger != null) {
        showSettingsToast(
          messenger,
          device == null
              ? 'Signed out everywhere else'
              : '${device.name} signed out',
        );
      }
    } on OnlineException catch (e) {
      if (messenger != null) {
        showSettingsToast(messenger, onlineProblemText(e.problem));
      }
    } catch (_) {
      if (messenger != null) {
        showSettingsToast(messenger, onlineProblemText(OnlineProblem.service));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final OnlineAccount? account = ref.watch(onlineAccountProvider);
    if (account == null) return const SizedBox.shrink();
    final OnlineState state = watchOnlineState(ref, account);
    final DateTime now = ref.watch(appClockProvider).now();

    final bool on = state.stage != OnlineStage.off;
    final bool moving = state.stage == OnlineStage.moving;
    final bool ready = on && !moving && state.stage != OnlineStage.signedOut;
    final bool showDrop = ready || state.copyKept;

    if (ready && _loadedFor != state.stage) {
      _loadedFor = state.stage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadDevices();
      });
    } else if (!ready) {
      _loadedFor = null;
    }

    final List<Widget> children = <Widget>[
      SettingsRowsCard(
        children: <Widget>[
          SettingsSwitchRow(
            label: 'Aurora online',
            sub: onlineToggleSub(state, now),
            value: on,
            onChanged: (bool next) {
              if (!next) {
                showOnlineOffSheet(context, account: account, on: true);
                return;
              }
              showOnlineSheet(
                context,
                account: account,
                start: state.copyKept
                    ? OnlineStart.existing
                    : OnlineStart.newAccount,
                email: state.email,
              );
            },
          ),
          if (ready)
            SettingsActionRow(
              label: 'Passphrase',
              sub: 'Forgot it? Set a new one here',
              cta: 'Change',
              onTap: () => showOnlineSheet(
                context,
                account: account,
                start: OnlineStart.change,
              ),
            ),
        ],
      ),
    ];

    if (state.signOut != OnlineSignOut.none) {
      final bool needsLogin = state.signOut == OnlineSignOut.needsLogin;
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _NoticeCard(
          title: 'Your browsers may still be signed in',
          body: needsLogin
              ? "I couldn't sign them out, because this phone is signed out "
                    'too. Sign in here and I do it right away.'
              : "I couldn't sign them out yet. I try again each time you open "
                    'Aurora.',
          background: c.peach,
          alert: true,
          action: needsLogin
              ? null
              : AuroraPillButton(
                  label: 'Try again',
                  expanded: true,
                  minHeight: 52,
                  onPressed: () {
                    unawaited(account.retrySignOut().catchError((Object _) {}));
                  },
                ),
        ),
      ]);
    }
    if (!on) {
      children.addAll(<Widget>[const SizedBox(height: 14), const _InfoCard()]);
    }
    if (moving) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _MovingCard(state: state),
      ]);
    }
    if (state.stage == OnlineStage.waiting) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _NoticeCard(
          title: "You're offline",
          body: onlineWaitingText(state.waiting),
          background: c.blue,
        ),
      ]);
    }
    if (state.stage == OnlineStage.failing) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _NoticeCard(
          title: "I couldn't sync",
          body: onlineFailingText(state.waiting),
          background: c.peach,
          alert: true,
          action: AuroraPillButton(
            label: state.trying ? 'Trying…' : 'Try again',
            expanded: true,
            minHeight: 52,
            onPressed: state.trying
                ? null
                : () {
                    unawaited(account.syncNow().catchError((Object _) {}));
                  },
          ),
        ),
      ]);
    }
    if (state.stage == OnlineStage.signedOut) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _NoticeCard(
          title: "You're signed out",
          body: 'Your things are safe on this phone. Sign in to sync again.',
          background: c.peach,
          alert: true,
          action: AuroraPillButton(
            label: 'Sign in',
            expanded: true,
            minHeight: 52,
            onPressed: () => showOnlineSheet(
              context,
              account: account,
              start: OnlineStart.existing,
              email: state.email,
            ),
          ),
        ),
      ]);
    }
    if (ready) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        _AddressCard(address: account.address, onCopy: _copy),
        const SizedBox(height: 14),
        _DevicesCard(
          devices: _devices,
          now: now,
          onSignOut: (OnlineDevice device) => _signOut(account, device),
          onSignOutAll: () => _signOut(account, null),
        ),
      ]);
    }
    if (showDrop) {
      children.addAll(<Widget>[
        const SizedBox(height: 14),
        AuroraPillButton(
          label: 'Delete the online copy',
          kind: AuroraPillButtonKind.danger,
          expanded: true,
          minHeight: 52,
          onPressed: () =>
              showOnlineOffSheet(context, account: account, on: false),
        ),
      ]);
    }
    children.addAll(<Widget>[
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(
          onlinePaneNote(state),
          style: theme.text.body15.copyWith(color: c.mute),
        ),
      ),
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard();

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r28),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'What goes online',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'Tasks, habits, meals, money, wishes, memories, calendar events '
            'and chat.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 10),
          Text(
            "Your data is locked on this phone before it's uploaded. Supabase "
            "and Vercel can't read what's in it. They can see your email, and "
            'when and how much you sync.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 18),
          Text(
            'What stays on this phone',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            "Your AI keys. Reminders ring here only, and food photos aren't "
            'part of your online copy.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
        ],
      ),
    );
  }
}

class _MovingCard extends StatelessWidget {
  const _MovingCard({required this.state});

  final OnlineState state;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r28),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  onlineMovingHead(state.move),
                  style: theme.text.title21.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  onlineMovingSub(state.move),
                  style: theme.text.body15.copyWith(color: c.mute),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: AuroraProgressBar(
              value: state.progress,
              height: 10,
              semanticLabel: 'Uploading',
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.title,
    required this.body,
    required this.background,
    this.alert = false,
    this.action,
  });

  final String title;
  final String body;
  final Color background;
  final bool alert;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(theme.radii.r28),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(title, style: theme.text.title18.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text(body, style: theme.text.body15.copyWith(color: c.ink)),
            if (action != null) ...<Widget>[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address, required this.onCopy});

  final String address;
  final Future<void> Function(String address) onCopy;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r28),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'Open it in any browser',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(theme.radii.r20),
            ),
            padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    address,
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AuroraPressable(
                  onTap: () => onCopy(address),
                  semanticLabel: 'Copy address',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          'Copy',
                          style: theme.text.body15.copyWith(
                            fontWeight: FontWeight.w600,
                            color: c.link,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Sign in there, then type your passphrase.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
        ],
      ),
    );
  }
}

class _DevicesCard extends StatelessWidget {
  const _DevicesCard({
    required this.devices,
    required this.now,
    required this.onSignOut,
    required this.onSignOutAll,
  });

  final List<OnlineDevice> devices;
  final DateTime now;
  final ValueChanged<OnlineDevice> onSignOut;
  final VoidCallback onSignOutAll;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(theme.radii.r28),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'Signed-in browsers',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          if (devices.isEmpty)
            Text(
              'None right now.',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
          for (final OnlineDevice device in devices)
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        device.name,
                        style: theme.text.body16.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        onlineDeviceSeen(device.seen, now),
                        style: theme.text.body15.copyWith(color: c.mute2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AuroraPressable(
                  onTap: () => onSignOut(device),
                  semanticLabel: 'Sign out ${device.name}',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 44,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'Sign out',
                          style: theme.text.body15.copyWith(
                            fontWeight: FontWeight.w600,
                            color: c.red,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          if (devices.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'After you sign one out, its saved data is cleared the next '
              'time Aurora is opened there with internet.',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
          ],
          if (devices.length > 1) ...<Widget>[
            const SizedBox(height: 12),
            AuroraPillButton(
              label: 'Sign out all',
              kind: AuroraPillButtonKind.soft,
              expanded: true,
              minHeight: 48,
              onPressed: onSignOutAll,
            ),
          ],
        ],
      ),
    );
  }
}

/// The "Turn off Aurora online?" / "Delete the online copy?" sheet.
Future<void> showOnlineOffSheet(
  BuildContext context, {
  required OnlineAccount account,
  required bool on,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: on ? 'Turn off Aurora online?' : 'Delete the online copy?',
    builder: (BuildContext sheetContext) =>
        _OnlineOffSheet(account: account, on: on),
  );
}

class _OnlineOffSheet extends StatefulWidget {
  const _OnlineOffSheet({required this.account, required this.on});

  final OnlineAccount account;
  final bool on;

  @override
  State<_OnlineOffSheet> createState() => _OnlineOffSheetState();
}

class _OnlineOffSheetState extends State<_OnlineOffSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _turnOff(bool deleteCopy) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    try {
      await widget.account.turnOff(deleteCopy: deleteCopy);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (messenger != null) {
        showSettingsToast(
          messenger,
          deleteCopy
              ? 'Online copy deleted'
              : widget.account.state.signOut == OnlineSignOut.none
              ? 'Aurora online is off'
              : "Off, but I couldn't sign out your browsers",
        );
      }
    } on OnlineException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = onlineProblemText(e.problem);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = onlineProblemText(OnlineProblem.service);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          widget.on ? 'Turn off Aurora online?' : 'Delete the online copy?',
          style: theme.text.title24.copyWith(color: c.ink),
        ),
        const SizedBox(height: 6),
        Text(
          widget.on
              ? 'This signs out every browser. This phone keeps everything.'
              : 'This phone keeps everything.',
          style: theme.text.body15.copyWith(color: c.mute),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: theme.text.body15.copyWith(
                color: c.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (widget.on) ...<Widget>[
          AuroraPillButton(
            label: 'Turn off, keep the online copy',
            expanded: true,
            minHeight: 56,
            onPressed: _busy ? null : () => _turnOff(false),
          ),
          const SizedBox(height: 8),
        ],
        AuroraPillButton(
          label: 'Delete the online copy',
          kind: AuroraPillButtonKind.danger,
          expanded: true,
          minHeight: 56,
          onPressed: _busy ? null : () => _turnOff(true),
        ),
        const SizedBox(height: 8),
        AuroraPillButton(
          label: widget.on ? 'Leave it on' : 'Keep it',
          kind: AuroraPillButtonKind.soft,
          expanded: true,
          minHeight: 56,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
