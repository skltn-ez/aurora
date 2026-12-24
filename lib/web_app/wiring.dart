/// The few lines that join the link package to this browser app.
///
/// The link package supplies the client that speaks to the phone and the
/// session it opens over the linked database. Until that client is plugged
/// in, the app still shows the code gate.
library;

import 'dart:async';

import 'package:aurora/link/link_ports.dart';

import 'session.dart';

/// Replaced with the link client when the two packages are joined.
BrowserLink createBrowserLink() => const PendingBrowserLink();

/// Replaced with the session builder when the two packages are joined.
BrowserSession? openBrowserSession(BrowserLink link) => null;

/// A link that stays at the code gate until the real client is wired in.
final class PendingBrowserLink implements BrowserLink {
  const PendingBrowserLink();

  @override
  BrowserLinkState get state => const BrowserLinkState(BrowserLinkStage.code);

  @override
  Stream<BrowserLinkState> watch() => Stream<BrowserLinkState>.value(state);

  @override
  Future<void> connect(String code) async {}

  @override
  Future<void> retry() async {}

  @override
  Future<void> disconnect() async {}
}
