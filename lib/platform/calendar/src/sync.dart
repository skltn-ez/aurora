/// Two-way sync between Aurora's calendar_events table and the Android
/// calendar provider, plus task mirroring into the home calendar.
///
/// Identity: every synced row gets `externalId` =
/// `i|<calendarId>|<eventId>|<beginMs>` (one per expanded instance) or
/// `x|<origExternalId>|<calendarId>|<eventId>|<beginMs>` for copies made by
/// "Sync between calendars". Copies also carry a `[aurora:copy <orig>]`
/// marker in the provider description and task mirrors a
/// `[aurora:task <id>]` marker, so loops are impossible even after the
/// local database is lost and everything is re-pulled from the provider.
/// Copies are a two-way mirror: an edit on either side is pushed to the
/// other, while a deleted copy stays deleted until the original changes.
/// Provider events Aurora did not create are only written when the user
/// changed them inside Aurora or in a linked calendar copy.
///
/// Conflict rule: each synced instance keeps the signature of the provider
/// state last seen in the sync state (a settings row). When provider and
/// database both differ from it, the provider version is treated as newer —
/// providers expose no reliable modification time — and the losing local
/// version is preserved by the repository's change-log row.
library;

import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../../../data/data.dart';
import 'native.dart';

part 'sync_fields.dart';
part 'sync_run.dart';
part 'sync_writes.dart';
part 'sync_copies.dart';
part 'sync_tasks.dart';
part 'sync_forget.dart';
part 'sync_guard.dart';

/// Settings key (JSON list of calendar ids) for the chosen calendars.
/// Missing or empty means nothing is chosen: Aurora only reads then, and
/// writes nothing to any calendar.
const calendarSelectionKey = 'calendarSelection';

/// Settings key holding the JSON sync state (per-instance signatures).
const calendarSyncStateKey = 'calendarSyncState';

const _backDays = 30;
const _aheadDays = 180;

/// How far before [fromDay] a still-overlapping event may start and still
/// be pulled / checked for remote deletion.
const _pullStartPaddingDays = 3;

const _taskMarker = '[aurora:task ';
const _copyMarker = '[aurora:copy ';

/// What one [CalendarSync.sync] run did.
class CalendarSyncReport {
  const CalendarSyncReport({
    required this.mode,
    this.permission = 'ok',
    this.added = 0,
    this.updated = 0,
    this.deleted = 0,
    this.pushed = 0,
    this.pushedDeleted = 0,
    this.moved = 0,
    this.created = 0,
    this.conflicts = 0,
    this.copiesAdded = 0,
    this.copiesUpdated = 0,
    this.copiesRemoved = 0,
    this.tasksPushed = 0,
    this.tasksRemoved = 0,
    this.held = 0,
    this.errors = const [],
  });

  /// 'both', 'read', 'denied' (no calendar permission) or 'empty' (no
  /// calendars to sync).
  final String mode;
  final String permission;
  final int added;
  final int updated;
  final int deleted;
  final int pushed;
  final int pushedDeleted;
  final int moved;
  final int created;
  final int conflicts;
  final int copiesAdded;
  final int copiesUpdated;
  final int copiesRemoved;
  final int tasksPushed;
  final int tasksRemoved;

  /// Provider deletions this run held back (see the deletion brake): the
  /// number wanted, when more than five. Nothing was deleted then.
  final int held;
  final List<String> errors;

  @override
  String toString() =>
      'CalendarSyncReport($mode added:$added updated:$updated '
      'deleted:$deleted pushed:$pushed conflicts:$conflicts '
      'copies:+$copiesAdded ~$copiesUpdated -$copiesRemoved '
      'tasks:$tasksPushed/−$tasksRemoved errors:${errors.length})';
}

/// The wall-clock fields of one event instance, exactly as stored in
/// `calendar_events`. [endMinutes] counts minutes from local midnight of
/// [day], so overnight and multi-day events keep their real end.
class _Fields {
  const _Fields({
    required this.title,
    required this.day,
    required this.startMinutes,
    required this.endMinutes,
    required this.allDay,
    required this.timeZone,
  });

  final String title;
  final String day;
  final int? startMinutes;

  /// Minutes from midnight of [day] to the (exclusive) end. Null for
  /// single-day all-day events.
  final int? endMinutes;
  final bool allDay;
  final String? timeZone;

  String get signature =>
      '$title|$day|${startMinutes ?? -1}|${endMinutes ?? -1}|'
      '$allDay|${timeZone ?? ''}';
}

class _MutableReport {
  String mode = 'both';
  String permission = 'ok';
  int added = 0;
  int updated = 0;
  int deleted = 0;
  int pushed = 0;
  int pushedDeleted = 0;
  int moved = 0;
  int created = 0;
  int conflicts = 0;
  int copiesAdded = 0;
  int copiesUpdated = 0;
  int copiesRemoved = 0;
  int tasksPushed = 0;
  int tasksRemoved = 0;
  int held = 0;
  bool holdDeletes = false;
  final List<String> errors = [];

  CalendarSyncReport build() => CalendarSyncReport(
    mode: mode,
    permission: permission,
    added: added,
    updated: updated,
    deleted: deleted,
    pushed: pushed,
    pushedDeleted: pushedDeleted,
    moved: moved,
    created: created,
    conflicts: conflicts,
    copiesAdded: copiesAdded,
    copiesUpdated: copiesUpdated,
    copiesRemoved: copiesRemoved,
    tasksPushed: tasksPushed,
    tasksRemoved: tasksRemoved,
    held: held,
    errors: List.unmodifiable(errors),
  );
}

class CalendarSync {
  /// [allowWrites] false makes every run read only, whatever the settings say.
  /// The native handle is then wrapped so that a write throws, so no path can
  /// insert, update or delete a phone event while writing is off.
  CalendarSync({
    required this.db,
    required this.ctx,
    required CalendarNative native,
    this.allowWrites = true,
    SettingsRepository? settings,
  }) : native = allowWrites ? native : ReadOnlyCalendarNative(native),
       _settings = settings ?? SettingsRepository(db, ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  /// Reads always go through; writes only when [allowWrites] is true.
  final CalendarNative native;

  /// False while calendar writing is switched off (see `calendarWritesEnabled`
  /// in lib/shell/services.dart).
  final bool allowWrites;
  final SettingsRepository _settings;

  late final _calendars = CalendarRepository(db, ctx);

  Future<void>? _tail;

  /// Reconcile provider and database. Serialised like ReminderSync: calls
  /// queue so two syncs never interleave.
  Future<CalendarSyncReport> sync() {
    final run = (_tail ?? Future.value()).then((_) => _syncNow());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// The calendars the user chose, intersected with what the provider
  /// reports. Missing selection setting = every calendar.
  Future<List<NativeCalendar>> selectedCalendars() async {
    final all = await native.listCalendars();
    final ids = await _selectionIds();
    // Nothing chosen reads the visible calendars only, never the hidden ones.
    if (ids == null) return all.where((c) => c.visible).toList();
    final wanted = ids.toSet();
    return all.where((c) => wanted.contains(c.id)).toList();
  }

  /// Raw selection setting: null = not set (all calendars), otherwise the
  /// stored id list (possibly empty = none chosen).
  Future<List<String>?> _selectionIds() async {
    final raw = await _settings.getString(calendarSelectionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final v in list) '$v'];
    } on FormatException {
      return const [];
    }
  }

  Future<String> _effectiveZone() async {
    final z = await _settings.getString(SettingKeys.timeZone) ?? '';
    return z.isEmpty ? ctx.zoneName : z;
  }

  // ---- externalId codec -------------------------------------------------

  static String eventKey(String calId, int eventId, int beginMs) =>
      'i|$calId|$eventId|$beginMs';

  static String copyKey(String origExt, String calId, int eventId, int begin) =>
      'x|$origExt|$calId|$eventId|$begin';

  /// (calendarId, eventId, beginMs) of an `i|` key, null when malformed.
  static (String, int, int)? parseEventKey(String ext) {
    final p = ext.split('|');
    if (p.length != 4 || p[0] != 'i') return null;
    return (p[1], int.tryParse(p[2]) ?? -1, int.tryParse(p[3]) ?? -1);
  }

  /// (origExt, calendarId, eventId, beginMs) of an `x|` key.
  static (String, String, int, int)? parseCopyKey(String ext) {
    final p = ext.split('|');
    // x|i|cal|evt|begin|cal2|evt2|begin2
    if (p.length != 8 || p[0] != 'x' || p[1] != 'i') return null;
    return (
      p.sublist(1, 5).join('|'),
      p[5],
      int.tryParse(p[6]) ?? -1,
      int.tryParse(p[7]) ?? -1,
    );
  }

  static int? eventIdOf(String ext) {
    final e = parseEventKey(ext);
    if (e != null) return e.$2;
    return parseCopyKey(ext)?.$3;
  }

  // ---- markers ----------------------------------------------------------

  static final _taskMarkerRe = RegExp(r'\[aurora:task ([^\]]+)\]');
  static final _copyMarkerRe = RegExp(r'\[aurora:copy ([^\]]+)\]');

  // ---- field conversion -------------------------------------------------

  /// Most provider deletions one run may make (task mirrors not counted).
  static const _deleteBrake = 5;

  static const _taskDurationMinutes = 30;

  /// How far ahead a repeating event is copied between calendars.
  static const _copyAheadDays = 30;
}
