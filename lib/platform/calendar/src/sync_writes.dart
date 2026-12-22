part of 'sync.dart';

extension CalendarSyncWrites on CalendarSync {
  /// Provider deletions this run would make: pushed deletes of rows Aurora
  /// removed, orphan copies, and the old event of each move.
  int _countProviderDeletes(
    Map<String, NativeEventInstance> pulled,
    List<CalendarEvent> rows,
    Map<String, CalendarEvent> byExt,
    Map<String, NativeCalendar> byId,
    Map<String, String> state,
    Set<String> selectedIds, {
    required bool readOnly,
    required bool between,
  }) {
    if (readOnly) return 0;
    bool writable(String calId) => byId[calId]?.writable ?? false;
    var n = 0;
    for (final entry in pulled.entries) {
      final eid = CalendarSync.eventIdOf(entry.key) ?? -1;
      if (!byExt.containsKey(entry.key) &&
          state[entry.key] != null &&
          eid > 0 &&
          writable(entry.value.calendarId)) {
        n++;
      }
    }
    for (final row in rows) {
      final ext = row.externalId;
      if (ext == null) continue;
      final parsed = CalendarSync.parseEventKey(ext);
      if (parsed != null &&
          parsed.$1 != row.source &&
          selectedIds.contains(row.source) &&
          writable(row.source) &&
          writable(parsed.$1)) {
        n++;
      }
      if (between && ext.startsWith('x|')) {
        final p = CalendarSync.parseCopyKey(ext);
        if (p != null && !byExt.containsKey(p.$1) && writable(row.source)) {
          n++;
        }
      }
    }
    return n;
  }

  /// The calendar task mirrors and new events go to: the one the user chose
  /// as home. There is no fallback, so a home that was never chosen gets no
  /// mirrors.
  Future<NativeCalendar?> _homeCalendar(
    List<NativeCalendar> selected,
    Map<String, NativeCalendar> byId,
  ) async {
    final raw = await _settings.getString(SettingKeys.calendarHome) ?? '';
    if (raw.isEmpty) return null;
    final c = byId[raw];
    if (c != null && c.writable && selected.any((s) => s.id == raw)) {
      return c;
    }
    return null;
  }

  // ---- phase D helpers ----------------------------------------------------

  /// Reads provider event [eventId] again right before Aurora writes to or
  /// deletes it. Returns true when the write may go ahead. Otherwise nothing
  /// is written:
  /// - the event is gone, or it is no longer in [expectedCal], or its
  ///   [marker] is missing from the description (only Aurora's own copies and
  ///   mirrors may be deleted);
  /// - or it changed since the last sync ([expectedSig] from [state]). Then
  ///   the change is pulled into [row] instead, so the newer provider version
  ///   wins and the local edit stays in the change log.
  Future<bool> _mayWrite(
    int eventId, {
    required String expectedCal,
    String? expectedSig,
    String? marker,
    CalendarEvent? row,
    String? extId,
    String? zone,
    Map<String, String>? state,
    _MutableReport? r,
  }) async {
    final fresh = await native.readEvent(eventId);
    if (fresh == null || fresh.calendarId != expectedCal) return false;
    if (marker != null && !(fresh.description ?? '').contains(marker)) {
      return false;
    }
    if (expectedSig == null || fresh.rrule != null) return true;
    final prov = _fieldsOfInstance(fresh, zone!);
    final sig = prov.signature;
    if (sig == expectedSig) return true;
    // Copies ('x|' keys) are pulled by the next run's copy phase instead.
    if (!extId!.startsWith('i|')) return false;
    final newExt = CalendarSync.eventKey(
      fresh.calendarId,
      fresh.eventId,
      fresh.beginMs,
    );
    await _calendars.upsertEvent(
      id: row?.id,
      title: prov.title,
      day: prov.day,
      startMinutes: prov.startMinutes,
      endMinutes: prov.endMinutes,
      allDay: prov.allDay,
      timeZone: prov.timeZone,
      source: fresh.calendarId,
      externalId: newExt,
      who: 'aurora',
      logChange: false,
    );
    state!.remove(extId);
    state[newExt] = sig;
    r!.updated++;
    return false;
  }

  /// Removes one provider instance. A single occurrence of a series is
  /// cancelled with an exception row, never by deleting the series. An edited
  /// occurrence (an exception row) is deleted, and its occurrence cancelled.
  Future<void> _removeFromProvider(NativeEventInstance inst) async {
    if (inst.originalEventId != null) {
      await native.deleteEvent(inst.eventId);
      await native.deleteOccurrence(
        inst.originalEventId!,
        inst.originalBeginMs!,
        allDay: inst.allDay,
      );
    } else if (inst.rrule != null) {
      await native.deleteOccurrence(
        inst.eventId,
        inst.beginMs,
        allDay: inst.allDay,
      );
    } else {
      await native.deleteEvent(inst.eventId);
    }
  }

  /// Writes an edit back to one provider instance and returns the id of the
  /// event that now holds it. A series occurrence becomes an exception row;
  /// the series itself is not changed.
  Future<int> _updateInstance(NativeEventInstance inst, EventWrite w) async {
    if (inst.rrule != null) {
      return native.updateOccurrence(
        inst.eventId,
        inst.beginMs,
        w,
        originalAllDay: inst.allDay,
      );
    }
    await native.updateEvent(inst.eventId, w);
    return inst.eventId;
  }

  Future<void> _pushNewEvent(
    CalendarEvent row,
    Set<String> selectedIds,
    Map<String, NativeCalendar> byId,
    NativeCalendar? home,
    String zone,
    _MutableReport r,
    Map<String, String> state,
  ) async {
    var calId = row.source;
    var cal = byId[calId];
    if (cal == null || !selectedIds.contains(calId)) {
      cal = home;
      calId = home?.id ?? '';
    }
    if (cal == null || !cal.writable) return;
    final f = _fieldsOfRow(row, zone);
    try {
      final eventId = await native.insertEvent(
        _writeOf(f, calId: calId, zone: zone),
      );
      final (startMs, _) = _instantsOf(f, zone);
      final ext = CalendarSync.eventKey(calId, eventId, startMs);
      await _calendars.upsertEvent(
        id: row.id,
        title: f.title,
        day: f.day,
        startMinutes: f.startMinutes,
        endMinutes: f.endMinutes,
        allDay: f.allDay,
        timeZone: f.timeZone,
        source: calId,
        externalId: ext,
        who: 'aurora',
        logChange: false,
      );
      state[ext] = f.signature;
      r.created++;
    } catch (e) {
      r.errors.add('create ${row.title}: $e');
    }
  }

  /// Writes a row that has no provider event back into its calendar, as a
  /// new event, and records the new key.
  Future<void> _restoreRow(
    CalendarEvent row,
    String zone,
    Map<String, String> state,
    _MutableReport r,
  ) async {
    final f = _fieldsOfRow(row, zone);
    try {
      final id = await native.insertEvent(
        _writeOf(f, calId: row.source, zone: zone),
      );
      final (startMs, _) = _instantsOf(f, zone);
      final ext = CalendarSync.eventKey(row.source, id, startMs);
      await _calendars.upsertEvent(
        id: row.id,
        title: f.title,
        day: f.day,
        startMinutes: f.startMinutes,
        endMinutes: f.endMinutes,
        allDay: f.allDay,
        timeZone: f.timeZone,
        source: row.source,
        externalId: ext,
        who: 'aurora',
        logChange: false,
      );
      state[ext] = f.signature;
      r.created++;
    } catch (e) {
      r.errors.add('restore ${row.title}: $e');
    }
  }

  /// Sets a row's calendar back to the one the provider still holds it in.
  Future<void> _putRowBack(CalendarEvent row, String calendarId) =>
      _calendars.upsertEvent(
        id: row.id,
        title: row.title,
        day: row.day,
        startMinutes: row.startMinutes,
        endMinutes: row.endMinutes,
        allDay: row.allDay,
        timeZone: row.timeZone,
        source: calendarId,
        externalId: row.externalId,
        who: 'aurora',
        logChange: false,
      );

  Future<void> _moveEvent(
    CalendarEvent row,
    (String, int, int) old,
    Map<String, NativeEventInstance> pulled,
    Set<String> selectedIds,
    Map<String, NativeCalendar> byId,
    String zone,
    _MutableReport r,
    Map<String, String> state,
  ) async {
    final target = byId[row.source];
    final oldCal = byId[old.$1];
    if (target == null ||
        !selectedIds.contains(target.id) ||
        !target.writable ||
        oldCal == null ||
        !oldCal.writable) {
      return;
    }
    if (r.holdDeletes) return;
    final f = _fieldsOfRow(row, zone);
    // Keep the provider-side description/location when we have them.
    final inst = pulled[row.externalId!];
    // Not seen in this run's window: unclear, so nothing is written.
    if (inst == null) return;
    if (inst.rrule != null || inst.originalEventId != null) {
      // One occurrence of a series cannot move: the whole series would
      // move with it. Put the row back where the provider has it.
      await _calendars.upsertEvent(
        id: row.id,
        title: row.title,
        day: row.day,
        startMinutes: row.startMinutes,
        endMinutes: row.endMinutes,
        allDay: row.allDay,
        timeZone: row.timeZone,
        source: old.$1,
        externalId: row.externalId,
        who: 'aurora',
        logChange: false,
      );
      r.errors.add(
        'repeating event not moved (${row.title}): a single '
        'occurrence cannot change calendar',
      );
      return;
    }
    if (inst.guests) {
      // Invitations belong to the organiser's calendar: never copied away.
      await _calendars.upsertEvent(
        id: row.id,
        title: row.title,
        day: row.day,
        startMinutes: row.startMinutes,
        endMinutes: row.endMinutes,
        allDay: row.allDay,
        timeZone: row.timeZone,
        source: old.$1,
        externalId: row.externalId,
        who: 'aurora',
        logChange: false,
      );
      r.errors.add('event with guests not moved (${row.title})');
      return;
    }
    // Insert first, delete second: if the insert fails the old event is
    // still there, and if the delete fails the new copy is removed again.
    // Either way the event is never lost and never duplicated.
    if (!await _mayWrite(
      old.$2,
      expectedCal: old.$1,
      expectedSig: state[row.externalId!],
      row: row,
      extId: row.externalId!,
      zone: zone,
      state: state,
      r: r,
    )) {
      return;
    }
    final int eventId;
    try {
      eventId = await native.insertEvent(
        _writeOf(
          f,
          calId: target.id,
          description: inst.description,
          zone: zone,
          location: inst.location,
          reminders: inst.reminderMinutes,
        ),
      );
    } catch (e) {
      await _putRowBack(row, old.$1);
      r.errors.add('move ${row.title}: $e');
      return;
    }
    try {
      await _removeFromProvider(inst);
    } catch (e) {
      try {
        await native.deleteEvent(eventId);
      } catch (undo) {
        r.errors.add('move ${row.title}: copy left in ${target.id}: $undo');
      }
      await _putRowBack(row, old.$1);
      r.errors.add('move ${row.title}: $e');
      return;
    }
    final (startMs, _) = _instantsOf(f, zone);
    final ext = CalendarSync.eventKey(target.id, eventId, startMs);
    await _calendars.upsertEvent(
      id: row.id,
      title: f.title,
      day: f.day,
      startMinutes: f.startMinutes,
      endMinutes: f.endMinutes,
      allDay: f.allDay,
      timeZone: f.timeZone,
      source: target.id,
      externalId: ext,
      who: 'aurora',
      logChange: false,
    );
    state.remove(row.externalId!);
    state[ext] = f.signature;
    r.moved++;
  }

  // ---- phase E: copies ------------------------------------------------------

  /// Tombstone key remembering that the copy of [origExt] in [calId] at
  /// [beginMs] was deleted on purpose. The value is the signature the
}
