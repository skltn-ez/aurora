/// StepsSync: reads the phone's step counter and feeds Aurora's automatic
/// step habits. A phone without the sensor, or without the
/// ACTIVITY_RECOGNITION permission, is a normal state — sync simply
/// reports it and writes nothing. The permission is only ever *asked for*
/// through [requestPermission], which the UI calls from a user action;
/// nothing here prompts at startup.
library;

import '../../../data/data.dart';
import 'counter.dart';
import 'native.dart';

/// Settings key holding the JSON [StepTracker] state. Written raw (no
/// change-log row): internal bookkeeping, and a logged write per sync
/// would flood the history.
const stepCounterStateKey = 'stepCounterState';

/// How far back habit entries are refreshed from the tracker. Older days
/// keep whatever was recorded while the app ran.
const _feedWindowDays = 60;

class StepSyncReport {
  const StepSyncReport({
    required this.available,
    required this.permission,
    this.todaySteps = 0,
    this.habitsFed = 0,
    this.entriesWritten = 0,
  });

  /// False when the phone has no step counter sensor.
  final bool available;

  /// 'granted' or 'denied'.
  final String permission;
  final int todaySteps;
  final int habitsFed;
  final int entriesWritten;
}

class StepsSync {
  StepsSync({
    required this.db,
    required this.ctx,
    required this.native,
    HabitRepository? habits,
  }) : _habits = habits ?? HabitRepository(db, ctx);

  final AuroraDatabase db;
  final AppClock ctx;
  final StepsNative native;
  final HabitRepository _habits;

  Future<void>? _tail;

  /// Current permission state, passthrough for the settings UI.
  Future<String> permissionState() => native.permissionState();

  /// Ask for ACTIVITY_RECOGNITION. Call only from a user action.
  Future<void> requestPermission() => native.requestPermission();

  /// Read the counter, update day totals and feed step habits.
  /// Serialised so two syncs never interleave.
  Future<StepSyncReport> sync() {
    final run = (_tail ?? Future.value()).then((_) => _syncNow());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<StepSyncReport> _syncNow() async {
    if (!await native.hasSensor()) {
      return const StepSyncReport(available: false, permission: 'granted');
    }
    final permission = await native.permissionState();
    if (permission != 'granted') {
      return StepSyncReport(available: true, permission: permission);
    }
    final reading = await native.readCounter();
    if (!reading.available || reading.countSinceBoot == null) {
      return const StepSyncReport(available: false, permission: 'granted');
    }

    final tracker = StepTracker.fromJson(await _readState());
    final now = ctx.now().toUtc();
    final today = ctx.today();
    final bootDay = reading.bootTimeUtcMs == null
        ? null
        : dayInZone(
            DateTime.fromMillisecondsSinceEpoch(
              reading.bootTimeUtcMs!,
              isUtc: true,
            ),
            ctx.zoneName,
            ctx.zones,
          );
    tracker.apply(
      at: now,
      day: today,
      count: reading.countSinceBoot!,
      bootDay: bootDay,
    );
    await _writeState(tracker);

    return StepSyncReport(
      available: true,
      permission: permission,
      todaySteps: tracker.stepsOn(today),
      habitsFed: await _feedHabits(tracker, today),
      entriesWritten: _entriesWritten,
    );
  }

  int _entriesWritten = 0;

  /// Push recorded day totals into every automatic step habit. Only days
  /// whose value actually changed are written, so repeat syncs add
  /// nothing to the change history.
  Future<int> _feedHabits(StepTracker tracker, String today) async {
    final habits = await (db.select(db.habits)).get();
    final auto = habits
        .where((h) => h.kind == 'count' && h.unit == 'steps' && h.auto)
        .toList();
    if (auto.isEmpty) return 0;

    _entriesWritten = 0;
    final from = addDays(today, -_feedWindowDays);
    final days = tracker.days.entries
        .where((e) => e.value > 0 && e.key.compareTo(from) >= 0)
        .toList();
    for (final habit in auto) {
      for (final entry in days) {
        final existing = await _habits.entryOn(habit.id, entry.key);
        if ((existing?.value ?? 0) == entry.value) continue;
        await _habits.setEntry(
          habitId: habit.id,
          day: entry.key,
          value: entry.value,
          who: 'aurora',
        );
        _entriesWritten++;
      }
    }
    return auto.length;
  }

  Future<String?> _readState() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(stepCounterStateKey))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _writeState(StepTracker tracker) => db
      .into(db.settings)
      .insertOnConflictUpdate(
        Setting(
          key: stepCounterStateKey,
          type: 'string',
          value: tracker.toJson(),
        ).toCompanion(false),
      );
}
