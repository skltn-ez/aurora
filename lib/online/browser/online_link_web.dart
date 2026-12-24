/// Reads an email link from the browser's address and removes it at once.
library;

import 'package:web/web.dart' as web;

import 'online_link.dart';

/// The link parameters currently in the address, or [IncomingLink.none].
///
/// Any link parameters are stripped from the address before this returns,
/// so neither the router nor the history ever sees the tokens.
IncomingLink takeIncomingLinkFromAddress() {
  final String hash = web.window.location.hash;
  final IncomingAddress read = readIncomingAddress(hash);
  if (!read.link.isLink) return read.link;
  final web.Location location = web.window.location;
  web.window.history.replaceState(
    null,
    '',
    '${location.pathname}${location.search}${read.hash}',
  );
  return read.link;
}
