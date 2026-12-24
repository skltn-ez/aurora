part of 'planner.dart';

/// Steps for a habit's limit and note, and for questions about one habit.
extension _HabitSteps on Planner {
  /// A new habit. A limit needs a counted habit, so a yes or no one is
  /// answered instead of added as a limit.
  Step _addHabitStep(AddHabit r, bool fromService) {
    if (r.atMost && r.kind != HabitKind.count) return _mustCount(r.name);
    final every = r.everyMinutes;
    final reminder =
        r.time?.minutesSinceMidnight ??
        (every == null ? null : defaultHabitFromMinutes);
    return ActStep(
      AddHabitAction(
        name: r.name,
        kind: r.kind.name,
        weekdays: _habitDays(r.repeat),
        goal: r.kind == HabitKind.count ? r.goal.round() : null,
        unit: r.unit,
        reminderMinutes: reminder,
        everyMinutes: every,
        untilMinutes: every == null ? null : r.untilMinutes,
        note: cleanHabitNote(r.note),
        atMost: r.atMost,
      ),
      fromService: fromService,
    );
  }

  /// A change to a habit the user has: its note, its goal or its limit. Only
  /// what differs from the habit as it is becomes a change.
  Future<Step> _changeHabit(ChangeHabit r, bool fromService) async {
    final Habit? habit =
        await exactHabit(db, r.habit) ?? await findHabit(db, r.habit);
    if (habit == null) {
      final guess = await soundHabit(db, r.habit);
      if (guess != null) {
        return AskCorrectionStep(original: r, title: guess.name);
      }
      return _noHabit(r.habit);
    }
    final bool? setLimit = switch (r.atMostChange) {
      'at_most' => true,
      'at_least' => false,
      _ => null,
    };
    final int? goal = r.goal > 0 ? r.goal.round() : null;
    if ((setLimit == true || goal != null) && habit.kind != 'count') {
      return _mustCount(habit.name);
    }
    // A note given wins over clear_note; neither keeps the note.
    final String? note = r.note.trim().isNotEmpty
        ? cleanHabitNote(r.note)
        : (r.clearNote ? '' : null);
    final bool limitChanges =
        habit.kind == 'count' && setLimit != null && setLimit != habit.atMost;
    final bool goalChanges = goal != null && goal != habit.goal;
    final bool noteChanges = note != null && note != habit.note;
    final bool willBeLimit = setLimit ?? habit.atMost;
    if (habit.kind == 'count' &&
        willBeLimit &&
        (goal ?? habit.goal ?? 0) <= 0) {
      return const SayStep(
        'Say the most a day may have, such as "at most 2 cups".',
      );
    }
    if (!limitChanges && !goalChanges && !noteChanges) {
      return SayStep(alreadySetAnswer(habit.name));
    }
    return ActStep(
      ChangeHabitAction(
        habitId: habit.id,
        name: habit.name,
        unit: habit.unit ?? '',
        note: noteChanges ? note : null,
        goal: goalChanges || limitChanges ? (goal ?? habit.goal) : null,
        atMost: goalChanges || limitChanges ? willBeLimit : null,
      ),
      fromService: fromService,
    );
  }

  /// A question about one habit: answered from its saved rows, never a change.
  Future<Step> _habitQuestion(HabitQuestion r) async {
    final Habit? habit =
        await exactHabit(db, r.habit) ?? await findHabit(db, r.habit);
    if (habit == null) return _noHabit(r.habit);
    final String today = _today;
    final HabitEntry? entry =
        await (db.select(db.habitEntries)
              ..where((e) => e.habitId.equals(habit.id) & e.day.equals(today)))
            .getSingleOrNull();
    final int stepCount = (await (db.select(
      db.habitSteps,
    )..where((s) => s.habitId.equals(habit.id))).get()).length;
    return SayStep(
      habitQuestionAnswer(
        kind: r.kind,
        habit: habit,
        entry: entry,
        stepCount: stepCount,
        ctx: ctx,
        nowUtc: ctx.clock().toUtc(),
      ),
    );
  }

  SayStep _mustCount(String name) => SayStep(
    '"$name" must count something first, such as cups or glasses, before it '
    'can have a limit.',
  );

  SayStep _noHabit(String name) => SayStep(
    'There is no habit called "$name" yet. Add it first, such as "every day '
    '...".',
  );
}
