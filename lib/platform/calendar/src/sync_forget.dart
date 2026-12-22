part of 'sync.dart';

/// Forgetting calendars in Aurora only. When the user turns a calendar off,
/// or disconnects its provider, its events leave Aurora's database and its
/// sync records go with them. The phone is never written to: no provider
/// insert, update or delete happens here, and no change-log row is written.
///
/// The sync records must go too. A record without its row would make the
/// next sync treat the event as deleted in Aurora and delete it on the phone.
extension CalendarSyncForget on CalendarSync {
  /// Removes every event and sync record that belongs to [calIds], as Aurora
  /// events of those calendars and as copies of their events. Tasks are kept.
  Future<void> forgetCalendars(Set<String> calIds) {
    if (calIds.isEmpty) return Future<void>.value();
    final run = (_tail ?? Future.value()).then((_) => _forgetNow(calIds));
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _forgetNow(Set<String> calIds) async {
    final rows = await db.select(db.calendarEvents).get();
    for (final row in rows) {
      final String? ext = row.externalId;
      final bool gone =
          calIds.contains(row.source) ||
          (ext != null && _keyCals(ext).any(calIds.contains));
      if (gone) {
        await _calendars.deleteEvent(row.id, who: 'aurora', logChange: false);
      }
    }
    final Map<String, String> state = await _readState();
    state.removeWhere((String key, _) => _keyCals(key).any(calIds.contains));
    await _saveState(state);
  }

  /// Every calendar id a sync record key refers to: its own calendar, and for
  /// a copy both its calendar and the original's. Empty when malformed.
  static Set<String> _keyCals(String key) {
    final (String, int, int)? e = CalendarSync.parseEventKey(key);
    if (e != null) return <String>{e.$1};
    final (String, String, int, int)? c = CalendarSync.parseCopyKey(key);
    if (c != null) return <String>{c.$2, ..._keyCals(c.$1)};
    // del|<origExt>|<calId>|<begin>: a copy that was deleted on purpose.
    final RegExpMatch? d = RegExp(r'^del\|(.*)\|([^|]+)\|(\d+)$')
        .firstMatch(key);
    if (d != null) return <String>{d.group(2)!, ..._keyCals(d.group(1)!)};
    return <String>{};
  }
}
