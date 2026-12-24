/// The laptop shell over the browser's own in-memory database.
library;

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';

import '../../web_app/online_assistant.dart';
import '../../web_app/session.dart';

/// A [BrowserSession] over the page's memory database. There are no phone
/// calendars here, and the assistant has no AI key of its own.
final class OnlineBrowserSession implements BrowserSession {
  OnlineBrowserSession(this.db, this.clock, {required this.onClose})
    : assistant = createOnlineAssistant(db, clock);

  @override
  final AuroraDatabase db;

  @override
  final AppClock clock;

  @override
  final Assistant assistant;

  final Future<void> Function() onClose;
  bool _closed = false;

  @override
  Stream<List<SessionCalendar>> get calendars =>
      const Stream<List<SessionCalendar>>.empty();

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      final Assistant inner = assistant;
      if (inner is OnlineAssistant) await inner.dispose();
    } catch (_) {
      // Nothing is waiting for an answer any more.
    }
    try {
      await onClose();
    } catch (_) {
      // The database may already be closed by the browser side.
    }
  }
}
