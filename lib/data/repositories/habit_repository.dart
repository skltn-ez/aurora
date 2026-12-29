/// Habits: check-off, counted and routine kinds, entries per day, streaks and
/// the 28-day grid.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../habit_times.dart';
import '../ids.dart';
import '../models.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// Parse a habit's weekday csv ('0,1,2,3,4,5,6') to a set of ISO weekdays.
Set<int> parseWeekdays(String csv) =>
    csv.split(',').where((s) => s.isNotEmpty).map(int.parse).toSet();

String weekdaysCsv(Iterable<int> days) => (days.toList()..sort()).join(',');

/// The longest "Why or how" note a habit keeps.
const int habitNoteMaxLength = 200;

/// Trim a habit note and cut it to [habitNoteMaxLength] characters.
String cleanHabitNote(String? note) {
  final String trimmed = (note ?? '').trim();
  return trimmed.length <= habitNoteMaxLength
      ? trimmed
      : trimmed.substring(0, habitNoteMaxLength).trimRight();
}

class HabitRepository {
  HabitRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  Future<Habit?> _byId(String id) =>
      (db.select(db.habits)..where((h) => h.id.equals(id))).getSingleOrNull();

  Future<List<HabitStep>> _steps(String habitId) =>
      (db.select(db.habitSteps)
            ..where((s) => s.habitId.equals(habitId))
            ..orderBy([(s) => OrderingTerm.asc(s.position)]))
          .get();

  /// Create a habit. [kind] is 'check', 'count' or 'steps'; [weekdays] is a
  /// set of ISO weekdays (0 = Monday); [steps] is the routine step list.
  /// [atMost] applies to 'count' habits only, where [goal] is a limit.
  Future<Habit> createHabit({
    required String name,
    required String kind,
    int? goal,
    String? unit,
    Set<int> weekdays = const {0, 1, 2, 3, 4, 5, 6},
    int? reminderMinutes,
    int? reminderEveryMinutes,
    int? reminderUntilMinutes,
    String? timeZone,
    bool auto = false,
    bool atMost = false,
    String note = '',
    bool gapNudge = true,
    List<String> steps = const [],
    String source = 'user',
    String who = 'user',
  }) => db.transaction(() async {
    final repeat = cleanHabitRepeat(
      reminderMinutes,
      reminderEveryMinutes,
      reminderUntilMinutes,
    );
    final limit = kind == 'count' && atMost;
    final id = newId();
    final now = ctx.clock().toUtc().toIso8601String();
    await db
        .into(db.habits)
        .insert(
          Habit(
            id: id,
            name: name,
            kind: kind,
            goal: goal,
            unit: unit,
            weekdays: weekdaysCsv(weekdays),
            reminderMinutes: reminderMinutes,
            timeZone: reminderMinutes == null ? null : timeZone,
            reminderEveryMinutes: repeat?.every,
            reminderUntilMinutes: repeat?.until,
            auto: auto,
            atMost: limit,
            note: cleanHabitNote(note),
            gapNudge: gapNudge,
            source: source,
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
    for (var i = 0; i < steps.length; i++) {
      await db
          .into(db.habitSteps)
          .insert(HabitStep(habitId: id, position: i, body: steps[i]));
    }
    final after = {'habit:$id': await _snap.habit(id)};
    await _recorder.record(
      who: who,
      kind: 'habit',
      summary: 'Added $name',
      before: const {},
      after: after,
    );
    return (await _byId(id))!;
  });

  /// Replace a habit and (when [steps] is given) its routine steps. The note
  /// is trimmed to at most [habitNoteMaxLength] characters, and `atMost` only
  /// sticks for count habits.
  ///
  /// [stepsFrom] gives, for each of [steps], the position it had before, or
  /// null for a new step. With it, today's done steps move along with their
  /// steps. Earlier days only ever show how many steps were done, so they are
  /// left as they were.
  Future<void> updateHabit(
    Habit habit, {
    List<String>? steps,
    List<int?>? stepsFrom,
    String who = 'user',
  }) => db.transaction(() async {
    final before = {'habit:${habit.id}': await _snap.habit(habit.id)};
    final existing = await _byId(habit.id);
    if (existing == null) throw StateError('habit ${habit.id} is gone');
    final summary = existing.name == habit.name
        ? 'Edited ${habit.name}'
        : 'Renamed a habit to ${habit.name}';
    final clean = habit.copyWith(
      note: cleanHabitNote(habit.note),
      atMost: habit.kind == 'count' && habit.atMost,
    );
    await (db.update(db.habits)..where((h) => h.id.equals(habit.id))).write(
      clean
          .copyWith(updatedAtUtc: ctx.clock().toUtc().toIso8601String())
          .toCompanion(false),
    );
    if (steps != null) {
      await (db.delete(
        db.habitSteps,
      )..where((s) => s.habitId.equals(habit.id))).go();
      for (var i = 0; i < steps.length; i++) {
        await db
            .into(db.habitSteps)
            .insert(HabitStep(habitId: habit.id, position: i, body: steps[i]));
      }
      if (stepsFrom != null && habit.kind == 'steps') {
        await _moveDoneSteps(habit.id, stepsFrom);
      }
    }
    final after = {'habit:${habit.id}': await _snap.habit(habit.id)};
    await _recorder.record(
      who: who,
      kind: 'habit',
      summary: summary,
      before: before,
      after: after,
    );
  });

  /// Rewrites today's done positions after the steps changed places. Part of
  /// [updateHabit]'s transaction, so its change-log row covers this too.
  Future<void> _moveDoneSteps(String habitId, List<int?> stepsFrom) async {
    final day = ctx.today();
    final entry = await entryOn(habitId, day);
    final done = _parseDoneSteps(entry?.doneSteps);
    if (done == null) return;
    final moved = [
      for (var i = 0; i < stepsFrom.length; i++)
        if (done.contains(stepsFrom[i])) i,
    ].join(',');
    if (moved == entry!.doneSteps) return;
    await (db.update(db.habitEntries)
          ..where((e) => e.habitId.equals(habitId) & e.day.equals(day)))
        .write(HabitEntriesCompanion(doneSteps: Value(moved)));
  }

  Future<void> deleteHabit(String habitId, {String who = 'user'}) =>
      db.transaction(() async {
        final habit = await _byId(habitId);
        if (habit == null) return;
        final before = {'habit:$habitId': await _snap.habit(habitId)};
        await (db.delete(db.habits)..where((h) => h.id.equals(habitId))).go();
        await _recorder.record(
          who: who,
          kind: 'habit',
          summary: '${habit.name} deleted',
          before: before,
          after: <String, Object?>{'habit:$habitId': null},
        );
      });

  /// Today's entry row for a habit, if any.
  Future<HabitEntry?> entryOn(String habitId, String day) =>
      (db.select(db.habitEntries)
            ..where((e) => e.habitId.equals(habitId) & e.day.equals(day)))
          .getSingleOrNull();

  /// Write a habit's state for one day. [value] is the count/check amount;
  /// [doneSteps] is the set of done step positions for routines.
  Future<void> setEntry({
    required String habitId,
    required String day,
    int? value,
    Set<int>? doneSteps,
    String who = 'user',
  }) => db.transaction(
    () => _setEntry(
      habitId: habitId,
      day: day,
      value: value,
      doneSteps: doneSteps,
      who: who,
    ),
  );

  /// The [setEntry] body, run inside the caller's transaction so read-modify
  /// writes like [adjustCount] and [toggleStep] stay atomic.
  Future<void> _setEntry({
    required String habitId,
    required String day,
    int? value,
    Set<int>? doneSteps,
    String who = 'user',
  }) async {
    final habit = await _byId(habitId);
    if (habit == null) throw StateError('habit $habitId is gone');
    final before = {'habit:$habitId': await _snap.habitDay(habitId, day)};
    final existing = await entryOn(habitId, day);
    final doneCsv = doneSteps == null
        ? existing?.doneSteps
        : (doneSteps.toList()..sort()).join(',');
    final v = value ?? existing?.value ?? 0;
    // Only a log (a higher value or another step) moves the time. Lowering a
    // count must keep the earlier log time, so a long-gap reminder is not
    // reset.
    final bool logged =
        existing == null ||
        v > existing.value ||
        (doneSteps?.length ?? 0) >
            (_parseDoneSteps(existing.doneSteps)?.length ?? 0);
    final String atUtc = logged
        ? ctx.clock().toUtc().toIso8601String()
        : existing.atUtc;
    await db
        .into(db.habitEntries)
        .insertOnConflictUpdate(
          HabitEntry(
            habitId: habitId,
            day: day,
            value: v,
            doneSteps: doneCsv,
            atUtc: atUtc,
          ).toCompanion(false),
        );
    final summary = _entrySummary(habit, v, doneSteps, day);
    final after = {'habit:$habitId': await _snap.habitDay(habitId, day)};
    await _recorder.record(
      who: who,
      kind: 'habit',
      summary: summary,
      before: before,
      after: after,
    );
  }

  String _entrySummary(
    Habit habit,
    int value,
    Set<int>? doneSteps,
    String day,
  ) {
    switch (habit.kind) {
      case 'count':
        final order = isLimit(habit) ? 'of at most' : 'of';
        return '${habit.name}, $value $order ${habit.goal ?? 0} '
                '${habit.unit ?? ''}'
            .trim();
      case 'steps':
        final steps = doneSteps?.length ?? 0;
        return '${habit.name}, $steps steps done';
      default:
        return value > 0 ? '${habit.name}, done' : '${habit.name}, not done';
    }
  }

  /// Add [delta] to a count habit's amount for [day] (floored at 0). The read
  /// and the write share one transaction so quick taps are not lost.
  Future<void> adjustCount(
    String habitId,
    String day,
    int delta, {
    String who = 'user',
  }) => db.transaction(() async {
    final habit = await _byId(habitId);
    if (habit == null) return;
    final entry = await entryOn(habitId, day);
    final now = (entry?.value ?? 0) + delta;
    await _setEntry(
      habitId: habitId,
      day: day,
      value: now < 0 ? 0 : now,
      who: who,
    );
  });

  /// Toggle one step of a routine habit for [day]. The read and the write
  /// share one transaction so quick taps are not lost.
  Future<void> toggleStep(
    String habitId,
    String day,
    int position, {
    String who = 'user',
  }) => db.transaction(() async {
    final habit = await _byId(habitId);
    if (habit == null || habit.kind != 'steps') return;
    final entry = await entryOn(habitId, day);
    final done = <int>{...?_parseDoneSteps(entry?.doneSteps)};
    if (!done.remove(position)) done.add(position);
    await _setEntry(habitId: habitId, day: day, doneSteps: done, who: who);
  });

  static Set<int>? _parseDoneSteps(String? csv) =>
      csv == null || csv.isEmpty ? null : csv.split(',').map(int.parse).toSet();

  /// True for a count habit whose goal is a limit, not a target.
  static bool isLimit(Habit habit) => habit.kind == 'count' && habit.atMost;

  /// A limit habit is over when today's value is above the goal. A day with no
  /// entry is within the limit.
  static bool isOverLimit(Habit habit, HabitEntry? entry) =>
      isLimit(habit) && (entry?.value ?? 0) > (habit.goal ?? 0);

  /// Share of today's goal reached, 0..1 (mirrors the design's `share`). For a
  /// limit habit this fills towards the limit and stays full once over it.
  static double share(Habit habit, int stepCount, HabitEntry? entry) {
    switch (habit.kind) {
      case 'count':
        final goal = habit.goal ?? 0;
        if (goal <= 0) return (entry?.value ?? 0) > 0 ? 1 : 0;
        return ((entry?.value ?? 0) / goal).clamp(0.0, 1.0);
      case 'steps':
        if (stepCount == 0) return 0;
        final done = _parseDoneSteps(entry?.doneSteps)?.length ?? 0;
        return (done / stepCount).clamp(0.0, 1.0);
      default:
        return (entry?.value ?? 0) > 0 ? 1.0 : 0.0;
    }
  }

  /// Whether today reaches the goal. A limit habit is never "done": it is
  /// either within the limit or over it (see [isKept]).
  static bool isDone(Habit habit, int stepCount, HabitEntry? entry) =>
      !isLimit(habit) && share(habit, stepCount, entry) >= 1;

  /// Whether a day counts as kept: done for a normal habit, within the limit
  /// (also with no entry) for a limit habit.
  static bool isKept(Habit habit, int stepCount, HabitEntry? entry) =>
      isLimit(habit)
      ? !isOverLimit(habit, entry)
      : isDone(habit, stepCount, entry);

  /// The local `yyyy-MM-dd` a habit was created on, or null when its
  /// createdAtUtc cannot be read.
  String? createdDay(Habit habit) {
    final DateTime? at = DateTime.tryParse(habit.createdAtUtc);
    if (at == null) return null;
    return dayInZone(at.toUtc(), ctx.zoneName, ctx.zones);
  }

  /// Consecutive planned days kept. Normal habits count back from today,
  /// where an undone today does not break the streak (design rule). A limit
  /// habit counts kept days up to yesterday, from the day it was made, plus
  /// today only while today is within the limit. Unplanned weekdays neither
  /// count nor break the streak.
  Future<int> streak(String habitId, {String? asOfDay}) async {
    final habit = await _byId(habitId);
    if (habit == null) return 0;
    final planned = parseWeekdays(habit.weekdays);
    final steps = await _steps(habitId);
    final today = asOfDay ?? ctx.today();
    final entries = await (db.select(
      db.habitEntries,
    )..where((e) => e.habitId.equals(habitId))).get();
    final byDay = {for (final e in entries) e.day: e};

    if (isLimit(habit)) {
      final String? madeDay = createdDay(habit);
      var n = 0;
      var day = addDays(today, -1);
      while (daysBetween(day, today) <= 400) {
        if (madeDay != null && day.compareTo(madeDay) < 0) break;
        if (!planned.contains(weekdayOf(day))) {
          day = addDays(day, -1);
          continue;
        }
        if (!isKept(habit, steps.length, byDay[day])) break;
        n++;
        day = addDays(day, -1);
      }
      if (planned.contains(weekdayOf(today)) &&
          isKept(habit, steps.length, byDay[today])) {
        n++;
      }
      return n;
    }

    var n = 0;
    var day = today;
    // Today counts only when planned and done; an undone today does not break
    // the streak, it just is not counted (design rule).
    while (daysBetween(day, today) <= 400) {
      final wd = weekdayOf(day);
      if (!planned.contains(wd)) {
        day = addDays(day, -1);
        continue;
      }
      final done = isDone(habit, steps.length, byDay[day]);
      if (!done) {
        if (day == today) {
          day = addDays(day, -1);
          continue;
        }
        break;
      }
      n++;
      day = addDays(day, -1);
    }
    return n;
  }

  /// Streak plus the 28-day grid ending today.
  Future<HabitProgress> progress(String habitId, {String? asOfDay}) async {
    final habit = await _byId(habitId);
    if (habit == null) {
      return const HabitProgress(
        habitId: '',
        streak: 0,
        grid: [],
        doneToday: false,
      );
    }
    final planned = parseWeekdays(habit.weekdays);
    final steps = await _steps(habitId);
    final today = asOfDay ?? ctx.today();
    final entries = await (db.select(
      db.habitEntries,
    )..where((e) => e.habitId.equals(habitId))).get();
    final byDay = {for (final e in entries) e.day: e};
    bool keptOn(String day) => isKept(habit, steps.length, byDay[day]);

    final grid = <HabitDayCell>[];
    for (var i = 27; i >= 0; i--) {
      final d = addDays(today, -i);
      grid.add(
        HabitDayCell(
          day: d,
          planned: planned.contains(weekdayOf(d)),
          done: keptOn(d),
        ),
      );
    }
    return HabitProgress(
      habitId: habitId,
      streak: await streak(habitId, asOfDay: today),
      grid: grid,
      doneToday: planned.contains(weekdayOf(today)) && keptOn(today),
    );
  }

  Stream<List<Habit>> watchAll() =>
      watchTables(db, [db.habits], () => db.select(db.habits).get());

  /// Habits planned for [day] (its ISO weekday is in their weekday set).
  Stream<List<Habit>> watchDueOn(String day) => watchTables(
    db,
    [db.habits],
    () async {
      final wd = weekdayOf(day);
      final all = await db.select(db.habits).get();
      return all.where((h) => parseWeekdays(h.weekdays).contains(wd)).toList();
    },
  );

  /// Entries for one day across all habits.
  Stream<List<HabitEntry>> watchEntriesOn(String day) => watchTables(db, [
    db.habitEntries,
  ], () => (db.select(db.habitEntries)..where((e) => e.day.equals(day))).get());

  /// The ordered routine steps of one habit. Live.
  Stream<List<HabitStep>> watchSteps(String habitId) => watchTables(
    db,
    [db.habitSteps],
    () =>
        (db.select(db.habitSteps)
              ..where((s) => s.habitId.equals(habitId))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get(),
  );

  Stream<HabitProgress> watchProgress(String habitId) => watchTables(db, [
    db.habits,
    db.habitSteps,
    db.habitEntries,
  ], () => progress(habitId));
}
