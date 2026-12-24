/// Joins the link package to this browser app: the client that speaks to the
/// phone, and the session it opens over the linked database.
library;

import 'dart:async';

import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/platform/reminders/src/time_zones.dart';

import 'browser_store.dart';
import 'session.dart';

/// The version text packed with this page. The phone holds the same one.
const String kWebVersion = String.fromEnvironment('AURORA_WEB_VERSION');

/// Connects to the address this page came from, and at once when this browser
/// was let in before.
BrowserLink createBrowserLink() {
  final BrowserStore store = createBrowserStore();
  final LinkClient client = LinkClient(
    base: store.origin,
    version: kWebVersion,
    memory: store,
    onVersionMismatch: store.reloadOnce,
  );
  unawaited(client.retry());
  return client;
}

Future<BrowserSession?> openBrowserSession(BrowserLink link) async {
  final LinkSession? session = link is LinkClient ? link.session : null;
  if (session == null) return null;
  AppClock clock;
  try {
    clock = await deviceAppClock();
  } catch (_) {
    clock = AppClock(clock: DateTime.now);
  }
  return LinkedSession(session, clock);
}

/// A [BrowserSession] over one live connection to the phone.
final class LinkedSession implements BrowserSession {
  LinkedSession(this._link, this.clock) : db = AuroraDatabase(_link.database) {
    final SettingsRepository settings = SettingsRepository(db, clock);
    assistant = AssistantEngine(
      db: db,
      ctx: clock,
      remote: _link.ai,
      settings: settings,
      chat: ChatRepository(db, clock),
      tasks: TaskRepository(db, clock),
      habits: HabitRepository(db, clock),
      food: FoodRepository(db, clock),
      money: MoneyRepository(db, clock, settings),
      calendar: CalendarRepository(db, clock),
      memory: MemoryRepository(db, clock),
      history: HistoryRepository(db, clock),
      groups: GroupRepository(db, clock),
    );
  }

  final LinkSession _link;

  @override
  final AuroraDatabase db;

  @override
  final AppClock clock;

  @override
  late final AssistantEngine assistant;

  late final Future<List<SessionCalendar>> _calendars = _readCalendars();

  Future<List<SessionCalendar>> _readCalendars() async {
    try {
      return <SessionCalendar>[
        for (final LinkCalendar c in await _link.calendars())
          SessionCalendar(id: c.id, name: c.name, color: c.colour),
      ];
    } catch (_) {
      return const <SessionCalendar>[];
    }
  }

  @override
  Stream<List<SessionCalendar>> get calendars =>
      Stream<List<SessionCalendar>>.fromFuture(_calendars);

  @override
  Future<void> close() async {
    try {
      await assistant.dispose();
    } catch (_) {
      // A turn that was waiting for the phone has nothing to wait for.
    }
    try {
      await db.close().timeout(const Duration(seconds: 2));
    } catch (_) {
      // The connection is already gone.
    }
  }
}
