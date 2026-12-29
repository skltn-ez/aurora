/// Turns change-log rows into the entries Analytics shows: the app's own
/// notes are left out, settings read as words, and a run of taps on the same
/// value becomes one entry. Works on reading, so rows saved by an older
/// version come out clean too and nothing stored is rewritten.
library;

import 'aurora_database.dart';
import 'change_log.dart';
import 'models.dart';
import 'repositories/settings_repository.dart';
import 'settings_keys.dart';

/// Taps on the same value this close together are one adjustment.
const Duration _sameAdjustment = Duration(minutes: 2);

const String _settingPrefix = 'setting:';
const String _categoryPrefix = 'category:';

/// The entries for [newestFirst], in the same order.
List<ChangeEntry> readableHistory(List<ChangeLog> newestFirst) {
  final List<_Run> runs = <_Run>[];
  for (final ChangeLog row in newestFirst) {
    final _Change? change = _Change.of(row);
    if (change != null) {
      if (change.isInternal) continue;
      // Saved again with the same value: nothing changed.
      if (row.beforeState == row.afterState) continue;
      if (runs.isNotEmpty && runs.last.takes(row, change)) {
        runs.last.add(row, change);
        continue;
      }
    }
    runs.add(_Run(row, change));
  }
  return <ChangeEntry>[
    for (final _Run run in runs)
      if (!run.cameBack) run.entry,
  ];
}

/// The one setting or category a row is about, or null for any other row.
class _Change {
  _Change(this.target, this.before, this.after);

  final String target;
  final Map<String, Object?>? before;
  final Map<String, Object?>? after;

  static _Change? of(ChangeLog row) {
    // Checked on the text first: most rows are something else, and some of
    // those are too large to decode for nothing.
    final String raw = row.afterState ?? '';
    if (!raw.startsWith('{"$_settingPrefix') &&
        !raw.startsWith('{"$_categoryPrefix')) {
      return null;
    }
    final Map<String, dynamic> after = decodeChangeState(row.afterState);
    final Map<String, dynamic> before = decodeChangeState(row.beforeState);
    final Set<String> targets = <String>{...before.keys, ...after.keys};
    if (targets.length != 1) return null;
    final String target = targets.single;
    return _Change(
      target,
      snapshotAtTarget(before, target),
      snapshotAtTarget(after, target),
    );
  }

  String? get settingKey => target.startsWith(_settingPrefix)
      ? target.substring(_settingPrefix.length)
      : null;

  bool get isInternal {
    final String? key = settingKey;
    return key != null && isInternalSetting(key);
  }

  /// Whether this row is one step of setting a value: any setting except the
  /// tracking switch, whose every flip stays on record, or a category's
  /// limit and nothing else about it.
  late final bool isStep = () {
    final String? key = settingKey;
    if (key != null) return key != SettingKeys.trackChanges;
    final Object? was = before?['data'];
    final Object? now = after?['data'];
    if (was is! Map || now is! Map) return false;
    return jsonEquals(
      <Object?, Object?>{...was}..remove('monthlyLimitMinor'),
      <Object?, Object?>{...now}..remove('monthlyLimitMinor'),
    );
  }();
}

/// One entry in the making: the newest row and the earlier steps it absorbed.
class _Run {
  _Run(this.newest, this.last) : oldest = newest, first = last;

  final ChangeLog newest;
  final _Change? last;
  ChangeLog oldest;
  _Change? first;
  final List<String> earlierIds = <String>[];

  /// Whether [row] is the step right before this run. Its result must be
  /// exactly what the run started from, so one Undo can cover them all.
  bool takes(ChangeLog row, _Change change) {
    final _Change? start = first;
    if (start == null || !start.isStep || !change.isStep) return false;
    if (start.target != change.target ||
        oldest.undoOf != null ||
        row.undoOf != null ||
        oldest.undone != row.undone ||
        oldest.who != row.who ||
        oldest.day != row.day) {
      return false;
    }
    final DateTime? later = DateTime.tryParse(oldest.atUtc);
    final DateTime? earlier = DateTime.tryParse(row.atUtc);
    if (later == null || earlier == null) return false;
    return later.difference(earlier).abs() <= _sameAdjustment &&
        jsonEquals(start.before, change.after);
  }

  void add(ChangeLog row, _Change change) {
    oldest = row;
    first = change;
    earlierIds.add(row.id);
  }

  /// The steps ended where they began.
  bool get cameBack =>
      earlierIds.isNotEmpty && jsonEquals(first?.before, last?.after);

  ChangeEntry get entry => ChangeEntry(
    id: newest.id,
    seq: newest.seq,
    atUtc: newest.atUtc,
    day: newest.day,
    who: newest.who,
    kind: newest.kind,
    summary: _summary,
    undone: newest.undone,
    undoOf: newest.undoOf,
    earlierIds: List<String>.unmodifiable(earlierIds),
  );

  String get _summary {
    final String? key = last?.settingKey;
    if (key == null) return newest.summary;
    // An undo row describes the change it took back, which it holds as its
    // starting point.
    final bool isUndo = newest.undoOf != null;
    final Object? data = (isUndo ? last!.before : last!.after)?['data'];
    if (data is! Map) return newest.summary;
    final String value = '${data['value']}';
    // The calendar's name was only known when the change was made. Rows from
    // older versions have the calendar's number there instead.
    if (key == SettingKeys.calendarHome &&
        value.isNotEmpty &&
        !newest.summary.endsWith(' changed to $value')) {
      return newest.summary;
    }
    final String words = settingSummary(key, '${data['type']}', value);
    return isUndo ? 'Undid: $words' : words;
  }
}
