part of 'sync.dart';

extension CalendarSyncFields on CalendarSync {
  _Fields _fieldsOfInstance(NativeEventInstance inst, String zone) {
    final begin = DateTime.fromMillisecondsSinceEpoch(
      inst.beginMs,
      isUtc: true,
    );
    if (inst.allDay) {
      final day = CalendarSyncFields._utcDay(begin);
      final days = ((inst.endMs - inst.beginMs) / 86400000).round();
      return _Fields(
        title: inst.title,
        day: day,
        startMinutes: null,
        endMinutes: days > 1 ? days * 1440 : null,
        allDay: true,
        timeZone: null,
      );
    }
    final z = inst.timeZone ?? zone;
    final day = dayInZone(begin, z, ctx.zones);
    final start = minuteOfDayInZone(begin, z, ctx.zones);
    final endUtc = DateTime.fromMillisecondsSinceEpoch(inst.endMs, isUtc: true);
    final endDay = dayInZone(endUtc, z, ctx.zones);
    final endMin = minuteOfDayInZone(endUtc, z, ctx.zones);
    return _Fields(
      title: inst.title,
      day: day,
      startMinutes: start,
      endMinutes: daysBetween(day, endDay) * 1440 + endMin,
      allDay: false,
      timeZone: CalendarSyncFields._zoneKey(inst.timeZone, false, zone),
    );
  }

  _Fields _fieldsOfRow(CalendarEvent row, String zone) => _Fields(
    title: row.title,
    day: row.day,
    startMinutes: row.startMinutes,
    endMinutes: row.endMinutes,
    allDay: row.allDay,
    timeZone: CalendarSyncFields._zoneKey(row.timeZone, row.allDay, zone),
  );

  /// The explicit zone of a row or provider event. Null for all-day events
  /// and for the device zone, so an event Aurora pushed with the device zone
  /// does not come back as a change on the next pull.
  /// The provider read window, in epoch ms, for the days [fromDay]..[toDay].
  static (int, int) pullWindowMs(String fromDay, String toDay) {
    final from = parseDay(fromDay);
    final to = parseDay(toDay);
    final fromMs = DateTime.utc(from.year, from.month, from.day)
        .subtract(const Duration(days: _pullStartPaddingDays))
        .millisecondsSinceEpoch;
    final toMs = DateTime.utc(to.year, to.month, to.day)
        .add(const Duration(days: _pullStartPaddingDays + 1))
        .millisecondsSinceEpoch;
    return (fromMs, toMs);
  }

  /// The sync key of a pulled instance. A copy (its [orig] marker names the
  /// original) keeps its copy key only while the original's calendar is chosen.
  /// Otherwise it is an ordinary event: keyed as a copy it would be an orphan,
  /// and an orphan is deleted from the phone; as an ordinary event it is read.
  static String pulledKey(
    String desc,
    String calId,
    int eventId,
    int beginMs,
    Set<String> selectedIds,
  ) {
    final String? orig = CalendarSync._copyMarkerRe.firstMatch(desc)?.group(1);
    final String? origCal = orig == null
        ? null
        : CalendarSync.parseEventKey(orig)?.$1;
    if (orig != null && origCal != null && selectedIds.contains(origCal)) {
      return CalendarSync.copyKey(orig, calId, eventId, beginMs);
    }
    return CalendarSync.eventKey(calId, eventId, beginMs);
  }

  /// The place of a pulled event, null when it has none.
  static String? placeOf(NativeEventInstance inst) {
    final String text = inst.location?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static String? _zoneKey(String? tz, bool allDay, String zone) =>
      allDay || tz == null || tz.isEmpty || tz == zone ? null : tz;

  static String _utcDay(DateTime utc) =>
      '${utc.year}-${two(utc.month)}-${two(utc.day)}';

  static int _utcMidnightMs(String day) {
    final p = parseDay(day);
    return DateTime.utc(p.year, p.month, p.day).millisecondsSinceEpoch;
  }

  /// UTC instants for writing [f] back to the provider.
  (int, int) _instantsOf(_Fields f, String zone) {
    if (f.allDay) {
      final start = CalendarSyncFields._utcMidnightMs(f.day);
      final minutes = f.endMinutes ?? 1440;
      return (start, start + minutes * 60000);
    }
    final z = f.timeZone ?? zone;
    final start = resolveLocal(
      z,
      f.day,
      f.startMinutes ?? 0,
      ctx.zones,
    ).millisecondsSinceEpoch;
    final end = f.endMinutes;
    var endMs = start + 30 * 60000;
    if (end != null) {
      endMs = resolveLocal(
        z,
        addDays(f.day, end ~/ 1440),
        end % 1440,
        ctx.zones,
      ).millisecondsSinceEpoch;
      if (endMs <= start) endMs = start + 60000;
    }
    return (start, endMs);
  }

  EventWrite _writeOf(
    _Fields f, {
    required String calId,
    String? description,
    String? rrule,
    required String zone,
    String? location,
    List<int> reminders = const [],
  }) {
    final (startMs, endMs) = _instantsOf(f, zone);
    return EventWrite(
      calendarId: calId,
      title: f.title,
      description: description,
      location: location,
      reminders: reminders,
      allDay: f.allDay,
      startMs: startMs,
      endMs: endMs,
      timeZone: f.timeZone ?? zone,
      rrule: rrule,
    );
  }

  /// Does this row's instance overlap the provider pull window?
  bool _rowOverlapsWindow(
    CalendarEvent row,
    int fromMs,
    int toMs,
    String zone,
  ) {
    final f = _fieldsOfRow(row, zone);
    final (start, end) = _instantsOf(f, zone);
    return start < toMs && end > fromMs;
  }

  // ---- sync state --------------------------------------------------------

  /// Per-externalId signature of the provider state last synced. Kept in a
  /// settings row but written raw (no change-log row): it is internal
  /// bookkeeping, and a logged write per sync would flood the history the
  /// user actually reads.
  Future<Map<String, String>> _readState() async {
    final raw = await _settings.getString(calendarSyncStateKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return {};
      return {
        for (final e in map.entries)
          if (e.value is String) '${e.key}': e.value as String,
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> _saveState(Map<String, String> state) {
    final value = jsonEncode(state);
    return db
        .into(db.settings)
        .insertOnConflictUpdate(
          Setting(
            key: calendarSyncStateKey,
            type: 'string',
            value: value,
          ).toCompanion(false),
        );
  }
}
