part of 'sync.dart';

extension CalendarSyncRun on CalendarSync {
  Future<CalendarSyncReport> _syncNow() async {
    final r = _MutableReport();
    final way =
        await _settings.getString(SettingKeys.calendarSyncWay) ?? 'both';
    // Writing needs a calendar the user chose. With no selection saved
    // Aurora only reads, so "every calendar" is never written to by default.
    final chosen = await _selectionIds() != null;
    final readOnly = way != 'both' || !chosen;
    r.mode = readOnly ? 'read' : 'both';
    final between =
        await _settings.getBool(SettingKeys.calendarSyncBetween) && !readOnly;

    if (await native.permissionState() != 'granted') {
      r.permission = 'denied';
      return r.build();
    }

    final zone = await _effectiveZone();
    final calendars = await native.listCalendars();
    final byId = {for (final c in calendars) c.id: c};
    final ids = await _selectionIds();
    final selected = [
      for (final c in calendars)
        if (ids == null || ids.contains(c.id)) c,
    ];
    if (selected.isEmpty) {
      r.mode = 'empty';
      return r.build();
    }
    final selectedIds = {for (final c in selected) c.id};

    final today = ctx.today();
    final fromDay = addDays(today, -_backDays);
    final toDay = addDays(today, _aheadDays);
    final fromMs =
        DateTime.utc(
              parseDay(fromDay).year,
              parseDay(fromDay).month,
              parseDay(fromDay).day,
            )
            .subtract(const Duration(days: _pullStartPaddingDays))
            .millisecondsSinceEpoch;
    final toMs =
        DateTime.utc(
              parseDay(toDay).year,
              parseDay(toDay).month,
              parseDay(toDay).day,
            )
            .add(const Duration(days: _pullStartPaddingDays + 1))
            .millisecondsSinceEpoch;

    // ---- pull ------------------------------------------------------------
    final pulled = <String, NativeEventInstance>{};
    final pulledCals = <String>{};
    // taskId -> calendarId -> provider eventId, from [aurora:task] markers,
    // plus the provider signature of each mirror for change detection.
    final taskMirrors = <String, Map<String, int>>{};
    final taskMirrorSigs = <String, Map<String, String>>{};
    for (final cal in selected) {
      List<NativeEventInstance> insts;
      try {
        insts = await native.readEvents(
          calendarIds: [cal.id],
          fromMs: fromMs,
          toMs: toMs,
        );
      } catch (e) {
        r.errors.add('${cal.displayName}: $e');
        continue;
      }
      if (insts.isEmpty) {
        // A calendar that suddenly reads as empty is a failed read, not a
        // wiped calendar: nothing is deleted on the strength of it.
        final known = await (db.select(
          db.calendarEvents,
        )..where((e) => e.source.equals(cal.id))).get();
        if (known.length > 3) {
          r.errors.add(
            '${cal.displayName}: returned no events, but ${known.length} '
            'are known there: read failed',
          );
          continue;
        }
      }
      pulledCals.add(cal.id);
      for (final inst in insts) {
        final desc = inst.description ?? '';
        final taskId = CalendarSync._taskMarkerRe.firstMatch(desc)?.group(1);
        if (taskId != null) {
          taskMirrors.putIfAbsent(cal.id, () => {})[taskId] = inst.eventId;
          taskMirrorSigs.putIfAbsent(
            taskId,
            () => {},
          )[cal.id] = CalendarSyncTasks._mirrorSig(
            inst.title,
            inst.masterStartMs ?? inst.beginMs,
            inst.masterEnd ?? inst.endMs,
            inst.timeZone,
            inst.rrule,
          );
          continue;
        }
        final orig = CalendarSync._copyMarkerRe.firstMatch(desc)?.group(1);
        final key = orig != null
            ? CalendarSync.copyKey(orig, cal.id, inst.eventId, inst.beginMs)
            : CalendarSync.eventKey(cal.id, inst.eventId, inst.beginMs);
        pulled[key] = inst;
      }
    }

    // ---- reconcile --------------------------------------------------------
    final rowsAll = await (db.select(db.calendarEvents)).get();
    final byExtId = {for (final row in rowsAll) '${row.externalId}': row};
    final state = await _readState();
    // Signatures from before this run's reconcile: phase E needs them to
    // tell which side of a copy pair actually changed.
    final stateBefore = Map<String, String>.of(state);

    // Deletion brake: count the provider deletions this run wants, before it
    // makes any. Task mirrors are not counted. Over five, none is carried out
    // and both sides stay as they are.
    final wanted = _countProviderDeletes(
      pulled,
      rowsAll,
      byExtId,
      byId,
      state,
      selectedIds,
      readOnly: readOnly,
      between: between,
    );
    if (wanted > CalendarSync._deleteBrake) {
      r.holdDeletes = true;
      r.held = wanted;
    }

    for (final entry in pulled.entries) {
      final extId = entry.key;
      final inst = entry.value;
      final prov = _fieldsOfInstance(inst, zone);
      final provSig = prov.signature;
      final row = byExtId[extId];
      final st = state[extId];
      final calWritable = byId[inst.calendarId]?.writable ?? false;
      final canWrite = !readOnly && calWritable;

      if (row == null) {
        if (st != null) {
          // Aurora deleted this row earlier; the provider still has it.
          if (canWrite) {
            // Held by the deletion brake: keep the state entry, retry later.
            if (r.holdDeletes) continue;
            final eid = CalendarSync.eventIdOf(extId);
            if (eid != null && eid > 0) {
              try {
                if (await _mayWrite(
                  eid,
                  expectedCal: inst.calendarId,
                  expectedSig: st,
                  row: null,
                  extId: extId,
                  zone: zone,
                  state: state,
                  r: r,
                )) {
                  await _removeFromProvider(inst);
                  r.pushedDeleted++;
                  CalendarSyncCopies._tombstoneCopy(extId, provSig, state);
                }
                state.remove(extId);
              } catch (e) {
                // Keep the state entry so the delete is retried on the
                // next run instead of the row being pulled back in.
                r.errors.add('delete $extId: $e');
              }
            } else {
              state.remove(extId);
            }
          } else {
            state.remove(extId);
          }
        } else {
          await _calendars.upsertEvent(
            title: prov.title,
            day: prov.day,
            startMinutes: prov.startMinutes,
            endMinutes: prov.endMinutes,
            allDay: prov.allDay,
            timeZone: prov.timeZone,
            source: inst.calendarId,
            externalId: extId,
            who: 'aurora',
            logChange: false,
          );
          state[extId] = provSig;
          r.added++;
        }
        continue;
      }

      if (row.source != inst.calendarId) continue; // move pending, phase D

      final dbSig = _fieldsOfRow(row, zone).signature;
      final bool remoteChanged;
      final bool localChanged;
      if (st == null) {
        // No recorded baseline: the provider is authoritative.
        remoteChanged = dbSig != provSig;
        localChanged = false;
      } else {
        remoteChanged = provSig != st;
        localChanged = canWrite && dbSig != st;
      }

      if (!remoteChanged && !localChanged) {
        state[extId] = provSig;
        continue;
      }
      if (remoteChanged && !localChanged) {
        await _calendars.upsertEvent(
          id: row.id,
          title: prov.title,
          day: prov.day,
          startMinutes: prov.startMinutes,
          endMinutes: prov.endMinutes,
          allDay: prov.allDay,
          timeZone: prov.timeZone,
          source: inst.calendarId,
          externalId: extId,
          who: 'aurora',
          logChange: false,
        );
        state[extId] = provSig;
        r.updated++;
      } else if (localChanged && !remoteChanged) {
        final eid = CalendarSync.eventIdOf(extId);
        if (eid != null && eid > 0) {
          try {
            final w = _writeOf(
              _fieldsOfRow(row, zone),
              calId: inst.calendarId,
              zone: zone,
            );
            if (!await _mayWrite(
              eid,
              expectedCal: inst.calendarId,
              expectedSig: st,
              row: row,
              extId: extId,
              zone: zone,
              state: state,
              r: r,
            )) {
              continue;
            }
            final newId = await _updateInstance(inst, w);
            state.remove(extId);
            final newExt = CalendarSync.eventKey(
              inst.calendarId,
              newId,
              w.startMs,
            );
            if (newExt != extId) {
              // The occurrence now starts elsewhere or lives in its own
              // exception row: follow it under its new key.
              await _calendars.upsertEvent(
                id: row.id,
                title: row.title,
                day: row.day,
                startMinutes: row.startMinutes,
                endMinutes: row.endMinutes,
                allDay: row.allDay,
                timeZone: row.timeZone,
                source: inst.calendarId,
                externalId: newExt,
                who: 'aurora',
                logChange: false,
              );
            }
            state[newExt] = dbSig;
            r.pushed++;
          } catch (e) {
            r.errors.add('update $extId: $e');
          }
        }
      } else {
        // Both sides changed: provider wins (treated as newer), the local
        // version is kept by the change-log row the upsert writes.
        await _calendars.upsertEvent(
          id: row.id,
          title: prov.title,
          day: prov.day,
          startMinutes: prov.startMinutes,
          endMinutes: prov.endMinutes,
          allDay: prov.allDay,
          timeZone: prov.timeZone,
          source: inst.calendarId,
          externalId: extId,
          who: 'aurora',
        );
        state[extId] = provSig;
        r.conflicts++;
      }
    }

    // ---- remote deletions -------------------------------------------------
    for (final row in rowsAll) {
      final ext = row.externalId;
      if (ext == null || pulled.containsKey(ext)) continue;
      final calId = row.source;
      if (!selectedIds.contains(calId) || !pulledCals.contains(calId)) {
        continue;
      }
      if (!_rowOverlapsWindow(row, fromMs, toMs, zone)) continue;
      if (!readOnly &&
          ext.startsWith('i|') &&
          state[ext] == null &&
          (byId[calId]?.writable ?? false)) {
        // Aurora has no sync record for this row, yet the provider lacks the
        // event: an undo put back an event Aurora had deleted. The provider
        // gets it again instead of the row being dropped.
        await _restoreRow(row, zone, state, r);
        continue;
      }
      final sig = _fieldsOfRow(row, zone).signature;
      await _calendars.deleteEvent(row.id, who: "aurora", logChange: false);
      // A provider-side delete of a copy is remembered, so phase E does
      // not recreate it on the next run.
      CalendarSyncCopies._tombstoneCopy(ext, sig, state);
      state.remove(ext);
      r.deleted++;
    }

    if (readOnly) {
      await _saveState(state);
      return r.build();
    }

    // Fresh view after the pull writes.
    final rowsNow = await (db.select(db.calendarEvents)).get();
    final nowByExt = {
      for (final row in rowsNow)
        if (row.externalId != null) row.externalId!: row,
    };
    final home = await _homeCalendar(selected, byId);

    // ---- phase D: moves and Aurora-created events -------------------------
    for (final row in rowsNow) {
      final ext = row.externalId;
      if (ext == null) {
        await _pushNewEvent(row, selectedIds, byId, home, zone, r, state);
        continue;
      }
      final parsed = CalendarSync.parseEventKey(ext);
      if (parsed == null || parsed.$1 == row.source) continue; // 'x|' or ok
      await _moveEvent(row, parsed, pulled, selectedIds, byId, zone, r, state);
    }

    // ---- phase E: copies between calendars --------------------------------
    if (between) {
      await _syncCopies(
        rowsNow,
        nowByExt,
        selected,
        byId,
        zone,
        fromMs,
        toMs,
        r,
        state,
        stateBefore,
        pulled,
      );
    }

    // ---- phase F: task mirrors ---------------------------------------------
    // Skip when the home calendar's read failed: without its instances we
    // cannot see existing mirrors and would insert duplicates.
    if (home != null && pulledCals.contains(home.id)) {
      await _syncTaskMirrors(
        taskMirrors,
        taskMirrorSigs,
        home,
        selectedIds,
        byId,
        fromDay,
        toDay,
        zone,
        r,
      );
    }

    await _saveState(state);
    return r.build();
  }
}
