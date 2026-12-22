/// Turns the phone's since-boot step counter into per-day totals.
///
/// `Sensor.TYPE_STEP_COUNTER` reports one cumulative number that resets on
/// reboot or sensor reset. [StepTracker] keeps the last reading plus a
/// `day -> steps` map (persisted as JSON by StepsSync) and turns each new
/// reading into deltas:
///
/// - counter went up: the delta belongs to the day of the reading —
///   unless whole days were skipped since the last reading (the app was
///   not opened), in which case the delta spans days we cannot split and
///   is recorded nowhere rather than dumped on today;
/// - counter went down: a reset happened, so the new total counts from
///   zero. It lands on today only when the boot day is today or
///   yesterday; an older counter spans days we cannot split, so it is
///   recorded nowhere;
/// - first reading: when the phone booted today the whole counter total is
///   today's count; when it booted earlier the total spans days we cannot
///   split, so it only becomes the baseline;
/// - missing days simply have no entry — nothing is invented;
/// - totals only ever grow, so a day can never go negative.
library;

import 'dart:convert';

import '../../../data/time.dart';

/// Persisted state: last counter value, when it was read, and the
/// per-day totals.
class StepTracker {
  StepTracker({
    this.lastCount,
    this.lastAtMs,
    this.lastDay,
    Map<String, int>? days,
  }) : days = days ?? <String, int>{};

  /// Last cumulative counter value seen, null before the first reading.
  int? lastCount;

  /// UTC milliseconds of the last reading.
  int? lastAtMs;

  /// Local `yyyy-MM-dd` of the last reading, used to spot skipped days.
  String? lastDay;

  /// `yyyy-MM-dd` -> steps recorded for that day.
  final Map<String, int> days;

  factory StepTracker.fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return StepTracker();
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return StepTracker();
      final daysRaw = map['days'];
      return StepTracker(
        lastCount: (map['lastCount'] as num?)?.toInt(),
        lastAtMs: (map['lastAtMs'] as num?)?.toInt(),
        lastDay: map['lastDay'] as String?,
        days: daysRaw is Map
            ? {
                for (final e in daysRaw.entries)
                  '${e.key}': (e.value as num?)?.toInt() ?? 0,
              }
            : null,
      );
    } on FormatException {
      return StepTracker();
    }
  }

  String toJson() => jsonEncode({
    'lastCount': lastCount,
    'lastAtMs': lastAtMs,
    'lastDay': lastDay,
    'days': days,
  });

  /// Steps recorded for [day], 0 when the day is unknown.
  int stepsOn(String day) => days[day] ?? 0;

  /// Apply one counter reading.
  ///
  /// [at] is the current instant, [day] its local `yyyy-MM-dd`, [count]
  /// the counter's cumulative value and [bootDay] the `yyyy-MM-dd` the
  /// phone booted on (null when unknown). Returns the days whose totals
  /// changed.
  Set<String> apply({
    required DateTime at,
    required String day,
    required int count,
    String? bootDay,
  }) {
    final changed = <String>{};
    final last = lastCount;
    if (last == null) {
      // First reading ever. A counter that started today counts only
      // today's steps; an older counter spans days we cannot split, so it
      // becomes the baseline instead.
      if (bootDay == day) {
        days[day] = count;
        changed.add(day);
      }
    } else {
      final delta = count - last;
      if (delta < 0) {
        // Reboot or sensor reset: [count] restarted from zero. It only
        // counts for today when the counter itself started today or
        // yesterday; an older boot spans days we cannot split, so those
        // steps are recorded nowhere.
        final boot = bootDay ?? lastDay ?? day;
        if (daysBetween(boot, day) <= 1) {
          days[day] = (days[day] ?? 0) + count;
          changed.add(day);
        }
      } else if (delta > 0) {
        // A delta is only placeable when no whole day was skipped since
        // the last reading. After a longer gap (the app was not opened
        // for days) the steps span days we cannot split, so they are
        // recorded nowhere instead of all landing on today.
        final gap = lastDay == null ? 0 : daysBetween(lastDay!, day);
        if (gap <= 1) {
          days[day] = (days[day] ?? 0) + delta;
          changed.add(day);
        }
      }
    }
    lastCount = count;
    lastAtMs = at.toUtc().millisecondsSinceEpoch;
    lastDay = day;
    _prune(day);
    return changed;
  }

  /// Keep roughly a year of days; older entries are dropped.
  void _prune(String today) {
    if (days.length < 400) return;
    final cutoff = addDays(today, -370);
    days.removeWhere((day, _) => day.compareTo(cutoff) < 0);
  }
}
