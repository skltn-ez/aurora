/// What the shell needs from either kind of connection: a Wi-Fi link to the
/// phone, or Aurora online.
library;

import 'dart:async';

import 'package:aurora/link/link_ports.dart';
import 'package:material_ui/material_ui.dart';

/// How the sync box should look right now.
enum WebSyncTone { ok, waiting, failing }

/// What a button under the sync text does.
enum WebSyncActionKind { retry, leave }

/// One button under the sync text.
final class WebSyncAction {
  const WebSyncAction(this.label, this.kind, {this.enabled = true});

  final String label;
  final WebSyncActionKind kind;
  final bool enabled;
}

/// What the shell needs from either kind of connection.
abstract interface class WebConnection {
  /// Pages can show data and take changes.
  bool get usable;

  /// Wi-Fi only: the phone is out of reach, so pages dim and a banner shows.
  bool get lost;

  /// True while a connection to Aurora online is open.
  bool get online;

  /// The colour of the dot in the sync box.
  WebSyncTone get tone;

  /// The line beside the dot.
  String get head;

  /// The line under the headline.
  String get sub;

  /// The buttons under the text.
  List<WebSyncAction> get actions;

  /// True while a retry the user asked for is running.
  bool get trying;

  /// Tries again now.
  Future<void> retry();

  /// Disconnects (Wi-Fi) or signs out (online). [context] is used for the
  /// "Sign out?" question when changes are waiting.
  Future<void> leave(BuildContext context);
}

String webClockText(DateTime? at) {
  if (at == null) return '';
  final DateTime local = at.toLocal();
  final String h = local.hour.toString().padLeft(2, '0');
  final String m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// The Wi-Fi connection, over the live link to the phone.
final class WifiConnection implements WebConnection {
  const WifiConnection(this.link, this.state);

  final BrowserLink link;
  final BrowserLinkState state;

  @override
  bool get usable => state.stage == BrowserLinkStage.connected;

  @override
  bool get lost => !usable;

  @override
  bool get online => false;

  @override
  WebSyncTone get tone => usable ? WebSyncTone.ok : WebSyncTone.failing;

  @override
  bool get trying => state.trying;

  @override
  String get head => usable ? 'In sync' : 'Not in sync';

  @override
  String get sub {
    if (usable) return 'With your phone, on your Wi-Fi';
    final String last = webClockText(state.lastSynced);
    return last.isEmpty
        ? 'With your phone, on your Wi-Fi'
        : 'Last synced $last';
  }

  @override
  List<WebSyncAction> get actions => usable
      ? const <WebSyncAction>[
          WebSyncAction('Disconnect', WebSyncActionKind.leave),
        ]
      : <WebSyncAction>[
          WebSyncAction(
            state.trying ? 'Trying…' : 'Try again',
            WebSyncActionKind.retry,
            enabled: !state.trying,
          ),
        ];

  @override
  Future<void> retry() => link.retry();

  @override
  Future<void> leave(BuildContext context) => link.disconnect();
}
