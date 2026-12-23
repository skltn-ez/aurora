/// The pure reminder planner: given tasks, events, habits, settings and the
/// clock, work out which reminders should be pending for the next
/// [horizonDays] days.
///
/// Everything here is deterministic and free of plugin or database types so it
/// can be tested with a fixed clock. The sync layer ([ReminderSync]) gathers
/// the inputs from the database and the scheduler turns the plan into OS
/// alarms.
library;

import 'package:intl/intl.dart';

import '../../../data/habit_times.dart';
import '../../../data/time.dart';

/// What a planned reminder is for.
enum ReminderKind {
  /// A task occurrence (one-off or repeating).
  task,

  /// A calendar event with a lead time.
  event,

  /// A habit on a planned weekday.
  habit,
}

/// One task occurrence inside the planning window.
class TaskReminderItem {
  const TaskReminderItem({
    required this.id,
    required this.title,
    required this.day,
    this.timeMinutes,
    this.timeZone,
    this.leadMinutes = 0,
    this.done = false,
  });

  final String id;
  final String title;

  /// The `yyyy-MM-dd` occurrence day.
  final String day;

  /// Wall-clock minute of day in [timeZone]; null = no time (nudged at the
  /// default reminder time instead).
  final int? timeMinutes;
  final String? timeZone;

  /// Minutes before the start to ring. 0 = at the start.
  final int leadMinutes;
  final bool done;
}

/// One calendar event inside the planning window.
class EventReminderItem {
  const EventReminderItem({
    required this.id,
    required this.title,
    required this.day,
    required this.startMinutes,
    this.timeZone,
    this.leadMinutes = 0,
  });

  final String id;
  final String title;
  final String day;
  final int startMinutes;
  final String? timeZone;

  /// Minutes before the start to ring. 0 = no reminder (the events table uses
  /// 0 for "none", unlike tasks where 0 means "at the start").
  final int leadMinutes;
}

/// A habit on one planned day inside the planning window.
class HabitReminderItem {
  const HabitReminderItem({
    required this.id,
    required this.name,
    required this.day,
    required this.reminderMinutes,
    this.everyMinutes,
    this.untilMinutes,
    this.timeZone,
    this.done = false,
    this.atMost = false,
    this.gapNudge = false,
    this.note = '',
    this.lastLogAtUtc,
  });

  final String id;
  final String name;
  final String day;

  /// Wall-clock minute of day for the first reminder.
  final int reminderMinutes;

  /// Repeat gap and last reminder minute, when this habit reminds more than
  /// once a day. Null means it reminds once at [reminderMinutes].
  final int? everyMinutes;
  final int? untilMinutes;
  final String? timeZone;
  final bool done;

  /// True for a count habit whose goal is a limit; those never get gap text.
  final bool atMost;

  /// True when a long gap between logs should change one reminder's text.
  final bool gapNudge;

  /// The habit's "Why or how" note, appended to gap text when there is one.
  final String note;

  /// When the day's log last happened (`HabitEntry.atUtc`), or null when the
  /// day has no log yet. Gap nudges count from here.
  final DateTime? lastLogAtUtc;
}

/// The reminder-related settings the planner needs, already resolved to
/// concrete values (the sync layer reads them from the settings table).
class ReminderSettings {
  const ReminderSettings({
    this.quietEnabled = true,
    this.quietFromMinutes = 1320,
    this.quietToMinutes = 420,
    this.defaultReminderMinutes = 540,
    this.snoozeMinutes = 10,
    this.defaultZone = 'UTC',
  });

  final bool quietEnabled;

  /// Quiet hours start, minute of day (default 22:00).
  final int quietFromMinutes;

  /// Quiet hours end, minute of day (default 07:00). May be earlier than
  /// [quietFromMinutes], meaning the window crosses midnight.
  final int quietToMinutes;

  /// Wall-clock minute used for items that have no time of their own.
  final int defaultReminderMinutes;
  final int snoozeMinutes;

  /// IANA zone used when an item has no zone of its own (the settings
  /// `timeZone`, already resolved; '' never reaches the planner).
  final String defaultZone;
}

/// One reminder the OS should have scheduled.
class PlannedReminder {
  const PlannedReminder({
    required this.key,
    required this.kind,
    required this.refId,
    required this.day,
    required this.title,
    required this.body,
    required this.ringAtUtc,
    required this.zone,
    required this.snoozeLabel,
    required this.automatic,
  });

  /// Stable identity: `task:<id>:<day>`, `event:<id>:<day>`,
  /// `habit:<id>:<day>` for a habit that reminds once, or
  /// `habit:<id>:<day>:<minute>` for each time of a repeating habit. The
  /// scheduler derives the OS notification id from it, so the same plan always
  /// produces the same ids.
  final String key;
  final ReminderKind kind;

  /// The task / event / habit id, for the Done action.
  final String refId;

  /// The `yyyy-MM-dd` occurrence day (for the Done action payload).
  final String day;
  final String title;

  /// The notification's second line, e.g. `Tomorrow, 9:00 am`.
  final String body;

  /// The UTC instant the notification should fire.
  final DateTime ringAtUtc;

  /// IANA zone the wall time was resolved in.
  final String zone;

  /// Action title for the Snooze button, e.g. `Snooze 10 min`.
  final String snoozeLabel;

  /// True for nudges Aurora generated (untimed items at the default reminder
  /// time). Only these are held back by quiet hours; anything whose time the
  /// user picked rings on time even inside quiet hours. That rule lives here,
  /// in [planReminders].
  final bool automatic;
}

/// The most single-item reminders the plan will produce, soonest first. Kept
/// separate from repeating habits so they can never push out a task, event or
/// single habit reminder.
const int reminderPlanCap = 200;

/// The most reminders the plan will ever produce in total, soonest first.
/// Android allows 500 alarms per app; 400 leaves room for snoozes and tests.
const int reminderTotalPlanCap = 400;

/// How many days ahead the plan covers, today included.
const int reminderHorizonDays = 14;

/// Is [minute] of a local day inside quiet hours?
///
/// Works for windows that cross midnight (`from` > `to`, the default
/// 22:00 -> 07:00) and for same-day windows (`from` < `to`). `from == to` is
/// treated as "no quiet hours"; the settings UI never produces it.
bool inQuietHours(int minute, int from, int to) {
  if (from == to) return false;
  return from < to
      ? minute >= from && minute < to
      : minute >= from || minute < to;
}

/// Move [minute] on [day] out of quiet hours: the first minute at or after it
/// that is not quiet. Always lands on [quietToMinutes]; a nudge in the
/// evening part of a crossing window lands the next morning.
(String, int) releaseFromQuiet(
  String day,
  int minute,
  ReminderSettings settings,
) {
  if (!settings.quietEnabled ||
      !inQuietHours(
        minute,
        settings.quietFromMinutes,
        settings.quietToMinutes,
      )) {
    return (day, minute);
  }
  final to = settings.quietToMinutes;
  // minute < to can only happen in the early-morning half of a crossing
  // window (or inside a same-day window); both release later the same day.
  // minute >= to means the evening half of a crossing window: release the
  // next morning.
  if (minute < to) return (day, to);
  return (addDays(day, 1), to);
}

/// `Snooze 10 min` / `Snooze 1 hour` / `Snooze 1 hour 30 min`, matching the
/// design's snooze button text.
String snoozeLabel(int minutes) {
  if (minutes % 60 == 0) {
    final h = minutes ~/ 60;
    return 'Snooze ${h == 1 ? '1 hour' : '$h hours'}';
  }
  if (minutes > 60) {
    return 'Snooze ${minutes ~/ 60} hour ${minutes % 60} min';
  }
  return 'Snooze $minutes min';
}

/// Plain words for a length of time: `30 minutes`, `1 hour`,
/// `1 hour 30 minutes`, `3 hours`.
String habitTimeWords(int minutes) {
  final int hours = minutes ~/ 60;
  final int rest = minutes % 60;
  final String hourText = switch (hours) {
    0 => '',
    1 => '1 hour',
    _ => '$hours hours',
  };
  final String restText = rest == 0
      ? ''
      : '$rest ${rest == 1 ? 'minute' : 'minutes'}';
  if (hourText.isEmpty) return restText;
  return restText.isEmpty ? hourText : '$hourText $restText';
}

/// Plain words for a repeat gap: `every hour`, `every 30 minutes`,
/// `every 2 hours`, `every 1 hour 30 minutes`.
String habitEveryWords(int minutes) =>
    minutes == 60 ? 'every hour' : 'every ${habitTimeWords(minutes)}';

/// The long-gap reminder's body, e.g. `You haven't logged this for 3 hours.
/// You wanted it every hour.` The note follows on a new line when there is
/// one.
String habitGapBody(int everyMinutes, {String note = ''}) {
  final String body =
      "You haven't logged this for ${habitTimeWords(3 * everyMinutes)}. "
      'You wanted it ${habitEveryWords(everyMinutes)}.';
  return note.isEmpty ? body : '$body\n$note';
}

final _dayFormat = DateFormat('EEE, d MMM');

/// The notification's second line: `Today, 6:30 pm` or a weekday date like
/// `Tue, 23 Dec, 9:00 am`. Only "Today" is relative, so the text stays true
/// whenever the alarm fires. [day] is the `yyyy-MM-dd` the displayed wall
/// time belongs to.
String reminderBody(AppClock ctx, String day, int minuteOfDay) {
  final label = day == ctx.today()
      ? 'Today'
      : _dayFormat.format(
          DateTime.utc(
            int.parse(day.substring(0, 4)),
            int.parse(day.substring(5, 7)),
            int.parse(day.substring(8, 10)),
          ),
        );
  return '$label, ${clockText(minuteOfDay)}';
}

String _zoneOf(String? itemZone, ReminderSettings settings) {
  final z = itemZone;
  return z == null || z.isEmpty ? settings.defaultZone : z;
}

PlannedReminder? _finish(
  AppClock ctx,
  ReminderSettings settings, {
  required String key,
  required ReminderKind kind,
  required String refId,
  required String day,
  required String title,
  required DateTime ringAtUtc,
  required String zone,
  required bool automatic,
  String? bodyDay,
  required int bodyMinute,
  String? bodyText,
}) {
  // Past reminders are skipped, not fired late.
  if (!ringAtUtc.isAfter(ctx.clock())) return null;
  return PlannedReminder(
    key: key,
    kind: kind,
    refId: refId,
    day: day,
    title: title,
    body: bodyText ?? reminderBody(ctx, bodyDay ?? day, bodyMinute),
    ringAtUtc: ringAtUtc,
    zone: zone,
    snoozeLabel: snoozeLabel(settings.snoozeMinutes),
    automatic: automatic,
  );
}

/// Work out every reminder that should be pending, soonest first, capped at
/// [cap] and never more than [reminderTotalPlanCap]. Single reminders are
/// chosen first, up to [reminderPlanCap], so repeating habits can never push
/// out a task, event or single habit reminder.
///
/// Quiet-hours rule: an exact time the user picked (a task's time, an event's
/// start, a habit's reminder minute) still rings inside quiet hours; only
/// [automatic] nudges — untimed items reminded at the default reminder time —
/// are held until quiet hours end. See [releaseFromQuiet].
List<PlannedReminder> planReminders({
  required AppClock ctx,
  required ReminderSettings settings,
  List<TaskReminderItem> tasks = const [],
  List<EventReminderItem> events = const [],
  List<HabitReminderItem> habits = const [],
  int horizonDays = reminderHorizonDays,
  int cap = reminderTotalPlanCap,
}) {
  final fromDay = ctx.today();
  final toDay = addDays(fromDay, horizonDays);
  bool inWindow(String day) =>
      day.compareTo(fromDay) >= 0 && day.compareTo(toDay) <= 0;

  final singles = <PlannedReminder>[];
  final repeats = <PlannedReminder>[];

  for (final t in tasks) {
    if (t.done || !inWindow(t.day)) continue;
    final zone = _zoneOf(t.timeZone, settings);
    if (t.timeMinutes != null) {
      // Timed task: ring `leadMinutes` before the picked time, even in quiet
      // hours. When the lead time has already passed but the start is still
      // ahead, ring at the start instead of skipping the reminder.
      final start = resolveLocal(zone, t.day, t.timeMinutes!, ctx.zones);
      var ring = start.subtract(Duration(minutes: t.leadMinutes));
      final now = ctx.clock();
      if (!ring.isAfter(now) && start.isAfter(now)) ring = start;
      final r = _finish(
        ctx,
        settings,
        key: 'task:${t.id}:${t.day}',
        kind: ReminderKind.task,
        refId: t.id,
        day: t.day,
        title: t.title,
        ringAtUtc: ring,
        zone: zone,
        automatic: false,
        bodyMinute: t.timeMinutes!,
      );
      if (r != null) singles.add(r);
    } else {
      // Untimed task: an automatic nudge at the default reminder time, held
      // by quiet hours when it would land inside them.
      final (day, minute) = releaseFromQuiet(
        t.day,
        settings.defaultReminderMinutes,
        settings,
      );
      final ring = resolveLocal(zone, day, minute, ctx.zones);
      final r = _finish(
        ctx,
        settings,
        key: 'task:${t.id}:${t.day}',
        kind: ReminderKind.task,
        refId: t.id,
        day: t.day,
        title: t.title,
        ringAtUtc: ring,
        zone: zone,
        automatic: true,
        bodyDay: day,
        bodyMinute: minute,
      );
      if (r != null) singles.add(r);
    }
  }

  for (final e in events) {
    // 0 lead means "no reminder" for events.
    if (e.leadMinutes <= 0 || !inWindow(e.day)) continue;
    final zone = _zoneOf(e.timeZone, settings);
    final start = resolveLocal(zone, e.day, e.startMinutes, ctx.zones);
    var ring = start.subtract(Duration(minutes: e.leadMinutes));
    final now = ctx.clock();
    if (!ring.isAfter(now) && start.isAfter(now)) ring = start;
    final r = _finish(
      ctx,
      settings,
      key: 'event:${e.id}:${e.day}',
      kind: ReminderKind.event,
      refId: e.id,
      day: e.day,
      title: e.title,
      ringAtUtc: ring,
      zone: zone,
      automatic: false,
      bodyMinute: e.startMinutes,
    );
    if (r != null) singles.add(r);
  }

  for (final h in habits) {
    if (h.done || !inWindow(h.day)) continue;
    final zone = _zoneOf(h.timeZone, settings);
    final times = habitReminderTimes(
      h.reminderMinutes,
      h.everyMinutes,
      h.untilMinutes,
    );
    final repeat = cleanHabitRepeat(
      h.reminderMinutes,
      h.everyMinutes,
      h.untilMinutes,
    );
    final repeating = repeat != null;
    // The first reminder at least 3 gaps after the day's last log carries the
    // long-gap text; every later one keeps its usual text. Limit habits and
    // reached goals never get it.
    int? gapMinute;
    String? gapBody;
    if (repeating && h.gapNudge && !h.atMost && !h.done) {
      // Hours before the first reminder are not part of the gap.
      final DateTime start = resolveLocal(
        zone,
        h.day,
        h.reminderMinutes,
        ctx.zones,
      );
      final DateTime? log = h.lastLogAtUtc;
      final DateTime base = log != null && log.isAfter(start) ? log : start;
      final DateTime threshold = base.add(Duration(minutes: 3 * repeat.every));
      for (final minute in times) {
        final ring = resolveLocal(zone, h.day, minute, ctx.zones);
        if (!ring.isBefore(threshold)) {
          gapMinute = minute;
          gapBody = habitGapBody(repeat.every, note: h.note);
          break;
        }
      }
    }
    for (final minute in times) {
      final ring = resolveLocal(zone, h.day, minute, ctx.zones);
      final r = _finish(
        ctx,
        settings,
        key: repeating
            ? 'habit:${h.id}:${h.day}:$minute'
            : 'habit:${h.id}:${h.day}',
        kind: ReminderKind.habit,
        refId: h.id,
        day: h.day,
        title: h.name,
        ringAtUtc: ring,
        zone: zone,
        automatic: false,
        bodyMinute: minute,
        bodyText: minute == gapMinute ? gapBody : null,
      );
      if (r != null) (repeating ? repeats : singles).add(r);
    }
  }

  int compare(PlannedReminder a, PlannedReminder b) {
    final c = a.ringAtUtc.compareTo(b.ringAtUtc);
    return c != 0 ? c : a.key.compareTo(b.key);
  }

  singles.sort(compare);
  repeats.sort(compare);

  final totalCap = cap < reminderTotalPlanCap ? cap : reminderTotalPlanCap;
  final singleCap = totalCap < reminderPlanCap ? totalCap : reminderPlanCap;
  final plan = <PlannedReminder>[...singles.take(singleCap)];
  final remaining = totalCap - plan.length;
  if (remaining > 0) plan.addAll(repeats.take(remaining));
  plan.sort(compare);
  return plan;
}
