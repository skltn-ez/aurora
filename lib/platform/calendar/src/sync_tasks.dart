part of 'sync.dart';

extension CalendarSyncTasks on CalendarSync {
  // ---- phase F: task mirrors -------------------------------------------------

  String _taskRrule(String repeat, String anchorDay) {
    switch (repeat) {
      case 'day':
        return 'FREQ=DAILY';
      case 'weekday':
        return 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR';
      case 'week':
        final days = const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
        return 'FREQ=WEEKLY;BYDAY=${days[weekdayOf(anchorDay)]}';
      default:
        return '';
    }
  }

  /// Signature of a provider mirror, comparable to [_taskDesired].
  static String _mirrorSig(
    String title,
    int startMs,
    int endMs,
    String? tz,
    String? rrule,
  ) => 'T|$title|$startMs|$endMs|${tz ?? ''}|${rrule ?? ''}';

  _TaskMirror _taskDesired(Task task, String zone) {
    final z = task.timeZone ?? zone;
    final start = resolveLocal(z, task.day, task.timeMinutes!, ctx.zones);
    final end = start.add(
      const Duration(minutes: CalendarSync._taskDurationMinutes),
    );
    final rrule = _taskRrule(task.repeat, task.day);
    // The provider expands recurrences in EVENT_TIMEZONE, so the mirror
    // must carry the zone the wall time was resolved in — otherwise a
    // 9:00 task drifts to 10:00 when the clocks change. A task without
    // its own zone follows the device zone.
    final providerTz = z.isEmpty ? null : z;
    return _TaskMirror(
      title: task.title,
      startMs: start.millisecondsSinceEpoch,
      endMs: end.millisecondsSinceEpoch,
      timeZone: providerTz,
      rrule: rrule,
      signature: CalendarSyncTasks._mirrorSig(
        task.title,
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        providerTz,
        rrule.isEmpty ? null : rrule,
      ),
    );
  }

  Future<void> _syncTaskMirrors(
    Map<String, Map<String, int>> taskMirrors,
    Map<String, Map<String, String>> taskMirrorSigs,
    NativeCalendar home,
    Set<String> selectedIds,
    Map<String, NativeCalendar> byId,
    String fromDay,
    String toDay,
    String zone,
    _MutableReport r,
  ) async {
    // taskId -> (calendarId -> eventId) across all pulled calendars.
    final mirrorIndex = <String, Map<String, int>>{};
    for (final entry in taskMirrors.entries) {
      for (final t in entry.value.entries) {
        mirrorIndex.putIfAbsent(t.key, () => {})[entry.key] = t.value;
      }
    }

    final tasks = await (db.select(db.tasks)).get();
    final desired = <String, _TaskMirror>{};
    for (final task in tasks) {
      if (isSampleId(task.id)) continue;
      if (task.timeMinutes == null) continue;
      final rule = repeatFromString(task.repeat);
      final occurs = rule == RepeatRule.never
          ? task.day.compareTo(fromDay) >= 0 && task.day.compareTo(toDay) <= 0
          : occurrenceDays(rule, task.day, fromDay, toDay).isNotEmpty;
      if (!occurs) continue;
      desired[task.id] = _taskDesired(task, zone);
    }

    // Create or update mirrors.
    for (final entry in desired.entries) {
      final mirrors = mirrorIndex[entry.key];
      final inHome = mirrors?[home.id];
      if (inHome != null) {
        // The task owns its mirror: whenever the provider state differs
        // from what the task wants, the provider is rewritten. External
        // edits to a mirror are therefore reverted on the next sync.
        final prov = taskMirrorSigs[entry.key]?[home.id];
        if (prov == entry.value.signature) continue;
        try {
          if (!await _mayWrite(
            inHome,
            expectedCal: home.id,
            marker: '$_taskMarker${entry.key}]',
          )) {
            continue;
          }
          await native.updateEvent(
            inHome,
            EventWrite(
              calendarId: home.id,
              title: entry.value.title,
              description: '$_taskMarker${entry.key}]',
              allDay: false,
              startMs: entry.value.startMs,
              endMs: entry.value.endMs,
              timeZone: entry.value.timeZone,
              rrule: entry.value.rrule.isEmpty ? null : entry.value.rrule,
            ),
            updateRule: true,
          );
          r.tasksPushed++;
        } catch (e) {
          r.errors.add('task mirror ${entry.key}: $e');
        }
        continue;
      }
      // Mirror exists only in another calendar (home changed): remove the
      // stale one, then create in home.
      if (mirrors != null) {
        for (final e in mirrors.entries) {
          final cal = byId[e.key];
          if (cal != null && cal.writable && selectedIds.contains(cal.id)) {
            try {
              if (await _mayWrite(
                e.value,
                expectedCal: cal.id,
                marker: '$_taskMarker${entry.key}]',
              )) {
                await native.deleteEvent(e.value);
              }
            } catch (_) {}
          }
        }
      }
      try {
        await native.insertEvent(
          EventWrite(
            calendarId: home.id,
            title: entry.value.title,
            description: '$_taskMarker${entry.key}]',
            allDay: false,
            startMs: entry.value.startMs,
            endMs: entry.value.endMs,
            timeZone: entry.value.timeZone,
            rrule: entry.value.rrule.isEmpty ? null : entry.value.rrule,
          ),
        );
        r.tasksPushed++;
      } catch (e) {
        r.errors.add('task mirror ${entry.key}: $e');
      }
    }

    // Orphan mirrors: task gone, untimed, or out of range.
    for (final entry in mirrorIndex.entries) {
      if (desired.containsKey(entry.key)) continue;
      for (final e in entry.value.entries) {
        final cal = byId[e.key];
        if (cal == null || !cal.writable || !selectedIds.contains(cal.id)) {
          continue;
        }
        try {
          if (!await _mayWrite(
            e.value,
            expectedCal: cal.id,
            marker: '$_taskMarker${entry.key}]',
          )) {
            continue;
          }
          await native.deleteEvent(e.value);
          r.tasksRemoved++;
        } catch (err) {
          r.errors.add('task mirror delete ${entry.key}: $err');
        }
      }
    }
  }
}

class _TaskMirror {
  const _TaskMirror({
    required this.title,
    required this.startMs,
    required this.endMs,
    required this.timeZone,
    required this.rrule,
    required this.signature,
  });

  final String title;
  final int startMs;
  final int endMs;
  final String? timeZone;
  final String rrule;
  final String signature;
}
