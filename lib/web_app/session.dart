/// What the browser app needs from one live connection to the phone.
///
/// The link package builds this over its own transport. Everything the
/// screens read comes through here, so tests can swap in in-memory fakes and
/// joining a real link is only a few lines in `main_web.dart`.
library;

import 'dart:async';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';

/// One calendar on the phone, with the name and colour the screens show.
final class SessionCalendar {
  const SessionCalendar({required this.id, required this.name, this.color});

  final String id;
  final String name;

  /// ARGB colour, or null when the phone calendar has none.
  final int? color;
}

/// Everything the browser pages read from the phone.
///
/// There is one database, on the phone. [db] is the live connection to it;
/// [assistant] is the same kind of assistant the phone runs, writing through
/// that database. [calendars] gives the phone's calendar names and colours.
abstract interface class BrowserSession {
  /// The phone's database. It may be backed by the live link rather than a
  /// local file; nothing is stored in the browser.
  AuroraDatabase get db;

  /// The assistant over the phone's database. It never uses the phone's
  /// microphone, notifications or timers, which stay on the phone.
  Assistant get assistant;

  /// The clock the screens use. The phone's time is the one that counts.
  AppClock get clock;

  /// The phone's calendars, by id. Emits once at once and again whenever the
  /// phone sends a new list.
  Stream<List<SessionCalendar>> get calendars;

  /// Called after the phone is reachable again so live reads can catch up.
  Future<void> refresh();

  /// Closes the browser's side of the session. The phone keeps its data.
  Future<void> close();
}

/// Builds the session for a connected link. Null means no session yet.
typedef BrowserSessionOpener = FutureOr<BrowserSession?> Function(
  BrowserLink link,
);
