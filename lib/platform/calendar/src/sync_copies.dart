part of 'sync.dart';

extension CalendarSyncCopies on CalendarSync {
  /// copy had when it was deleted; an unchanged original keeps it gone,
  /// a changed one may bring it back.
  static String _copyTombKey(String origExt, String calId, int begin) =>
      'del|$origExt|$calId|$begin';

  /// Record a copy deletion — either the provider event vanished (remote
  /// delete) or Aurora's row delete was pushed to the provider — so phase
  /// E does not recreate the copy while the original is unchanged.
  static void _tombstoneCopy(
    String extId,
    String sig,
    Map<String, String> state,
  ) {
    final p = CalendarSync.parseCopyKey(extId);
    if (p != null) {
      state[CalendarSyncCopies._copyTombKey(p.$1, p.$2, p.$4)] = sig;
    }
  }

  Future<void> _syncCopies(
    List<CalendarEvent> rows,
    Map<String, CalendarEvent> byExt,
    List<NativeCalendar> selected,
    Map<String, NativeCalendar> byId,
    String zone,
    int fromMs,
    int toMs,
    _MutableReport r,
    Map<String, String> state,
    Map<String, String> stateBefore,
    Map<String, NativeEventInstance> pulled,
  ) async {
    // Index copy rows by (origExt, targetCal, begin).
    final copies = <String, CalendarEvent>{};
    for (final row in rows) {
      final ext = row.externalId;
      if (ext == null || !ext.startsWith('x|')) continue;
      copies[ext] = row;
    }

    // Copies come only out of calendars the user can write to (holidays and
    // birthdays cannot be copied), and a repeating event only for the next
    // [CalendarSync._copyAheadDays] days, so a long series does not flood the other side.
    final today = ctx.today();
    final copyUntil = addDays(today, CalendarSync._copyAheadDays);
    bool origEligible(CalendarEvent row) {
      final ext = row.externalId;
      if (ext == null || !ext.startsWith('i|')) return false;
      if (!(byId[row.source]?.writable ?? false)) return false;
      if (!selected.any((c) => c.id == row.source)) return false;
      if (!_rowOverlapsWindow(row, fromMs, toMs, zone)) return false;
      final recurring = pulled[ext]?.rrule != null;
      if (recurring &&
          (row.day.compareTo(today) < 0 || row.day.compareTo(copyUntil) > 0)) {
        return false;
      }
      return true;
    }

    // Update or create copies for every eligible original. Copies are a
    // two-way mirror: whichever side changed since the last sync wins and
    // is pushed to the other. [stateBefore] holds the signatures from
    // before this run's reconcile, so "changed" means the provider (or a
    // local edit already pushed) moved, not just that the rows differ.
    for (final orig in rows) {
      if (!origEligible(orig)) continue;
      final origExt = orig.externalId!;
      final origParsed = CalendarSync.parseEventKey(origExt);
      if (origParsed == null) continue;
      final origBegin = origParsed.$3;
      var origFields = _fieldsOfRow(orig, zone);
      var origSig = origFields.signature;
      var origChanged = state[origExt] != stateBefore[origExt];
      // A recurring original is a whole series on the provider: pushing
      // one instance's fields back would rewrite every occurrence, so a
      // copy-side edit on it is not propagated (the original wins).
      final origRecurring = pulled[origExt]?.rrule != null;

      for (final target in selected) {
        if (target.id == orig.source || !target.writable) continue;
        // The eventId segment is unknown until the copy exists; find the
        // row by prefix instead. The begin segment is part of the copy's
        // identity, so a copy whose start moved lands under a new
        // externalId — for a non-recurring original there is only one
        // copy per target, so a begin mismatch still counts as the same
        // copy (a recurring original keeps strict begin matching, one
        // copy per instance).
        CalendarEvent? copyRow;
        CalendarEvent? movedCopy;
        for (final row in copies.values) {
          final p = CalendarSync.parseCopyKey(row.externalId!);
          if (p == null || p.$1 != origExt || p.$2 != target.id) continue;
          if (p.$4 == origBegin) {
            copyRow = row;
            break;
          }
          movedCopy ??= row;
        }
        copyRow ??= origRecurring ? null : movedCopy;
        if (copyRow == null) {
          // Respect a remembered deletion while the original is
          // unchanged; a changed original brings the copy back.
          final tombKey = CalendarSyncCopies._copyTombKey(
            origExt,
            target.id,
            origBegin,
          );
          final tombSig = state[tombKey];
          if (tombSig != null) {
            if (tombSig == origSig) continue;
            state.remove(tombKey);
          }
          // No copy yet: create it. The provider instance (if the database
          // was lost) would already have produced a row, so reaching here
          // means the copy really does not exist.
          try {
            final eventId = await native.insertEvent(
              _writeOf(
                origFields,
                calId: target.id,
                description: '$_copyMarker$origExt]',
                zone: zone,
              ),
            );
            final newExt = CalendarSync.copyKey(
              origExt,
              target.id,
              eventId,
              origBegin,
            );
            await _calendars.upsertEvent(
              title: origFields.title,
              day: origFields.day,
              startMinutes: origFields.startMinutes,
              endMinutes: origFields.endMinutes,
              allDay: origFields.allDay,
              timeZone: origFields.timeZone,
              source: target.id,
              externalId: newExt,
              who: 'aurora',
              logChange: false,
            );
            state[newExt] = origSig;
            r.copiesAdded++;
          } catch (e) {
            r.errors.add('copy $origExt->$target.id: $e');
          }
          continue;
        }

        final copyExt = copyRow.externalId!;
        final copySig = _fieldsOfRow(copyRow, zone).signature;
        if (copySig == origSig) {
          state[copyExt] = origSig;
          continue;
        }
        final copyChanged = state[copyExt] != stateBefore[copyExt];
        if (copyChanged && !origChanged && !origRecurring) {
          // Only the copy moved: the edit goes back to the original's
          // provider event and database row.
          final copyFields = _fieldsOfRow(copyRow, zone);
          final eid = origParsed.$2;
          if (eid > 0) {
            try {
              if (!await _mayWrite(
                eid,
                expectedCal: orig.source,
                expectedSig: state[origExt],
                row: orig,
                extId: origExt,
                zone: zone,
                state: state,
                r: r,
              )) {
                continue;
              }
              await native.updateEvent(
                eid,
                _writeOf(copyFields, calId: orig.source, zone: zone),
              );
              // The original's begin moved with the copy's edit, so its
              // externalId gets the new begin segment right away —
              // otherwise the next pull would see it as a different
              // event and churn the row.
              final (newStartMs, _) = _instantsOf(copyFields, zone);
              final newOrigExt = CalendarSync.eventKey(
                orig.source,
                eid,
                newStartMs,
              );
              await _calendars.upsertEvent(
                id: orig.id,
                title: copyFields.title,
                day: copyFields.day,
                startMinutes: copyFields.startMinutes,
                endMinutes: copyFields.endMinutes,
                allDay: copyFields.allDay,
                timeZone: copyFields.timeZone,
                source: orig.source,
                externalId: newOrigExt,
                who: 'aurora',
                logChange: false,
              );
              state.remove(origExt);
              state[newOrigExt] = copyFields.signature;
              state[copyExt] = copySig;
              origFields = copyFields;
              origSig = copyFields.signature;
              origChanged = true;
              r.copiesUpdated++;
              continue;
            } catch (e) {
              r.errors.add('copy back $origExt<-$target.id: $e');
              continue;
            }
          }
        }
        // The original wins: unchanged copy-side edits on a recurring
        // original land here too and are reverted.
        final eid = CalendarSync.parseCopyKey(copyExt)?.$3 ?? -1;
        if (eid <= 0) continue;
        try {
          if (!await _mayWrite(
            eid,
            expectedCal: target.id,
            expectedSig: state[copyExt],
            marker: '$_copyMarker$origExt]',
            row: copyRow,
            extId: copyExt,
            zone: zone,
            state: state,
            r: r,
          )) {
            continue;
          }
          await native.updateEvent(
            eid,
            _writeOf(origFields, calId: target.id, zone: zone),
          );
          await _calendars.upsertEvent(
            id: copyRow.id,
            title: origFields.title,
            day: origFields.day,
            startMinutes: origFields.startMinutes,
            endMinutes: origFields.endMinutes,
            allDay: origFields.allDay,
            timeZone: origFields.timeZone,
            source: target.id,
            externalId: copyExt,
            who: 'aurora',
            logChange: false,
          );
          state[copyExt] = origSig;
          r.copiesUpdated++;
        } catch (e) {
          r.errors.add('copy update $origExt->$target.id: $e');
        }
      }
    }

    // Orphan copies: the original is gone from Aurora entirely.
    for (final row in copies.values) {
      final ext = row.externalId!;
      final p = CalendarSync.parseCopyKey(ext);
      if (p == null) continue;
      if (byExt.containsKey(p.$1)) continue;
      if (r.holdDeletes) continue;
      final target = byId[row.source];
      if (target != null && target.writable) {
        try {
          // Only a copy that still carries this app's marker for this
          // original, in the calendar it was made in, may be deleted.
          if (await _mayWrite(
            p.$3,
            expectedCal: row.source,
            expectedSig: state[ext],
            marker: '$_copyMarker${p.$1}]',
            row: row,
            extId: ext,
            zone: zone,
            state: state,
            r: r,
          )) {
            await native.deleteEvent(p.$3);
          }
        } catch (e) {
          r.errors.add('copy delete $ext: $e');
        }
      }
      await _calendars.deleteEvent(row.id, who: "aurora", logChange: false);
      state.remove(ext);
      r.copiesRemoved++;
    }
  }
}
