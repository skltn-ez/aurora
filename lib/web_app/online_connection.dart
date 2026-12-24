/// The Aurora online connection as the shell sees it.
library;

import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'web_connection.dart';

/// The shell's view of an open online connection.
final class OnlineConnection implements WebConnection {
  const OnlineConnection({
    required this.browser,
    required this.state,
    required this.clock,
  });

  final OnlineBrowser browser;
  final OnlineBrowserState state;
  final AppClock clock;

  OnlineState get _sync => state.sync;

  @override
  bool get usable => true;

  @override
  bool get lost => false;

  @override
  bool get online => true;

  @override
  bool get trying => _sync.trying;

  @override
  WebSyncTone get tone => switch (_sync.stage) {
    OnlineStage.synced || OnlineStage.moving => WebSyncTone.ok,
    OnlineStage.waiting => WebSyncTone.waiting,
    OnlineStage.failing ||
    OnlineStage.signedOut ||
    OnlineStage.off => WebSyncTone.failing,
  };

  @override
  String get head => switch (_sync.stage) {
    OnlineStage.synced || OnlineStage.moving => 'In sync',
    OnlineStage.waiting => 'Offline',
    OnlineStage.failing => "Couldn't sync",
    OnlineStage.signedOut => 'Signed out',
    OnlineStage.off => 'Offline',
  };

  @override
  String get sub {
    switch (_sync.stage) {
      case OnlineStage.synced:
        if (_justNow) return 'Synced just now';
        return 'Last synced ${webClockText(_sync.lastSynced)}';
      case OnlineStage.waiting:
        if (_sync.trying) return 'Trying…';
        return waitingChangesText(_sync.waiting);
      case OnlineStage.failing:
        if (_sync.trying) return 'Trying…';
        return "The online service didn't answer. Try again in a moment.";
      case OnlineStage.moving:
        return 'Syncing…';
      case OnlineStage.signedOut:
        return 'Sign in again on this page.';
      case OnlineStage.off:
        return 'Aurora online is off.';
    }
  }

  bool get _justNow {
    final DateTime? last = _sync.lastSynced;
    if (last == null) return true;
    final DateTime now = clock.now().toUtc();
    final Duration age = now.difference(last.toUtc());
    return age.isNegative || age.inMinutes < 1;
  }

  @override
  List<WebSyncAction> get actions {
    final bool two =
        _sync.stage == OnlineStage.waiting ||
        _sync.stage == OnlineStage.failing;
    return <WebSyncAction>[
      if (two)
        WebSyncAction(
          _sync.trying ? 'Trying…' : 'Try again',
          WebSyncActionKind.retry,
          enabled: !_sync.trying,
        ),
      const WebSyncAction('Sign out', WebSyncActionKind.leave),
    ];
  }

  @override
  Future<void> retry() async {
    try {
      await browser.syncNow();
    } catch (_) {
      // The state already says what is wrong.
    }
  }

  @override
  Future<void> leave(BuildContext context) async {
    final int waiting = _sync.waiting;
    if (waiting > 0) {
      final bool? sure = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) =>
            _SignOutDialog(waiting: waiting),
      );
      if (sure != true) return;
    }
    await browser.signOut();
  }
}

/// "1 change isn't online yet. It'll be lost." and the plural.
String waitingChangesText(int count) => count == 1
    ? "1 change waiting. It'll sync when you're back online."
    : '$count changes waiting. They\'ll sync when you\'re back online.';

String leavingChangesText(int count) => count == 1
    ? "1 change isn't online yet. It'll be lost."
    : "$count changes aren't online yet. They'll be lost.";

class _SignOutDialog extends StatelessWidget {
  const _SignOutDialog({required this.waiting});

  final int waiting;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AlertDialog(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(
        'Sign out?',
        style: theme.text.title24.copyWith(color: c.ink),
      ),
      content: Text(
        leavingChangesText(waiting),
        style: theme.text.body16.copyWith(color: c.mute),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Stay',
            style: theme.text.body15Semi.copyWith(color: c.link),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            'Sign out',
            style: theme.text.body15Semi.copyWith(color: c.red),
          ),
        ),
      ],
    );
  }
}
