/// When the app was last in the foreground, kept as a plain setting so the
/// background run can read it. Written with no change-log row: it is a
/// heartbeat, not a change the user made.
library;

import '../../data/data.dart';

/// The settings key holding the UTC ISO time of the last foreground moment.
const String lastAppOpenKey = 'lastAppOpenAt';

/// Record "the app is in use now". Call on resume and on pause.
Future<void> recordAppOpen(AuroraDatabase db, AppClock ctx) async {
  final now = ctx.clock().toUtc().toIso8601String();
  await db
      .into(db.settings)
      .insertOnConflictUpdate(
        Setting(key: lastAppOpenKey, type: 'string', value: now),
      );
}

/// The last recorded foreground time, or null when unknown: never recorded,
/// unreadable, or in the future of [now] (a clock that moved back).
Future<DateTime?> readLastAppOpen(AuroraDatabase db, DateTime now) async {
  final row = await (db.select(
    db.settings,
  )..where((s) => s.key.equals(lastAppOpenKey))).getSingleOrNull();
  if (row == null) return null;
  final at = DateTime.tryParse(row.value);
  if (at == null) return null;
  final utc = at.toUtc();
  return utc.isAfter(now.toUtc()) ? null : utc;
}
