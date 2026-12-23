/// The OS-alarm boundary: everything the reminder scheduler needs from the
/// notification plugin, behind an interface so tests can use a fake.
library;

import 'planner.dart';
import 'payload.dart';

/// One alarm request handed to the OS.
class AlarmRequest {
  const AlarmRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.ringAtUtc,
    required this.zone,
    required this.payload,
    required this.exact,
    required this.snoozeLabel,
  });

  /// Stable OS notification id (see [ReminderScheduler.stableId]).
  final int id;
  final String title;
  final String body;

  /// The UTC instant to fire.
  final DateTime ringAtUtc;

  /// IANA zone name, used to build the platform's zoned date-time.
  final String zone;
  final String payload;

  /// True = exact alarm; false = inexact (used when the user has not granted
  /// exact alarms).
  final bool exact;

  /// Snooze action title, e.g. `Snooze 10 min`.
  final String snoozeLabel;
}

/// What the OS currently has pending, reduced to what the diff needs.
class PendingAlarm {
  const PendingAlarm({required this.id, this.title, this.payload});

  final int id;
  final String? title;
  final String? payload;
}

/// Platform alarms: schedule, cancel, list pending, check exact-alarm
/// permission, and show an immediate notification (test button).
abstract class AlarmGateway {
  /// Pending scheduled notifications (not yet shown).
  Future<List<PendingAlarm>> pendingAlarms();

  /// Schedule [request] to fire at [AlarmRequest.ringAtUtc].
  Future<void> scheduleAlarm(AlarmRequest request);

  /// Cancel the pending/shown notification [id].
  Future<void> cancelAlarm(int id);

  /// Whether exact alarms are currently allowed. When false the scheduler
  /// falls back to inexact alarms and reports it.
  Future<bool> canScheduleExact();

  /// Show a notification right now (the settings "Test it" button).
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  });
}

/// What one [ReminderScheduler.sync] run did.
class SyncReport {
  const SyncReport({
    required this.kept,
    required this.scheduled,
    required this.rescheduled,
    required this.cancelled,
    required this.dropped,
    this.failed = 0,
    required this.exactAllowed,
  });

  /// Pending alarms that already matched the plan; untouched.
  final int kept;

  /// New alarms scheduled.
  final int scheduled;

  /// Existing alarms whose time/title changed; cancelled and re-set.
  final int rescheduled;

  /// Pending alarms removed because the plan no longer wants them.
  final int cancelled;

  /// Plan entries skipped because their ring time had already passed.
  final int dropped;

  /// Alarms the OS refused to schedule or cancel. One failure never stops
  /// the rest; the UI can surface this count.
  final int failed;

  /// Whether exact alarms were allowed for this run. When false everything
  /// was scheduled inexact — the UI should surface this state.
  final bool exactAllowed;

  /// How many alarms the plan wants after this sync.
  int get planned => kept + scheduled + rescheduled;
}

/// Diffs a [List<PlannedReminder>] against what the OS has pending and changes
/// only the differences.
///
/// Ids are stable: each plan key maps to an FNV-1a hash of the key, probed
/// forward past any id already in use, so the same plan always yields the
/// same ids and two different keys can never share one.
class ReminderScheduler {
  ReminderScheduler(this.gateway);

  final AlarmGateway gateway;

  /// Stable 31-bit id for a plan key. [String.hashCode] is not stable across
  /// runs, so this uses FNV-1a instead.
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final id = hash & 0x3fffffff;
    return id == 0 ? 1 : id;
  }

  AlarmRequest _request(PlannedReminder p, int id, bool exact) => AlarmRequest(
    id: id,
    title: p.title,
    body: p.body,
    ringAtUtc: p.ringAtUtc,
    zone: p.zone,
    payload: reminderPayload(p),
    exact: exact,
    snoozeLabel: p.snoozeLabel,
  );

  /// Reconcile the OS alarms with [plan]. [now] is the current instant;
  /// entries at or before it are dropped. [exactAllowed] comes from
  /// [AlarmGateway.canScheduleExact]; when false everything is scheduled
  /// inexact and the report says so.
  ///
  /// [previousExactAllowed] is the mode the pending alarms were last set
  /// with; when it differs from [exactAllowed] every kept alarm is set
  /// again so the OS schedule matches the current permission.
  ///
  /// [activeKeys] are plan keys whose item still exists even though this
  /// occurrence produced no plan entry (its reminder time already passed).
  /// Their snoozed re-rings and shown notifications are kept; keys missing
  /// from both the plan and [activeKeys] belong to done or deleted items
  /// and have every related notification cancelled — including a snoozed
  /// re-ring and a notification that already fired and is only shown (the
  /// plugin's `cancel` removes shown notifications too).
  Future<SyncReport> sync(
    List<PlannedReminder> plan, {
    required DateTime now,
    required bool exactAllowed,
    bool? previousExactAllowed,
    Set<String> activeKeys = const {},
  }) async {
    // A plugin that cannot even list its alarms (a revoked permission, a
    // dead engine in the background isolate) must not take the whole sync
    // down: treat it as nothing pending and set the plan again. The next
    // successful sync then repairs whatever the OS actually kept.
    List<PendingAlarm> pending;
    try {
      pending = await gateway.pendingAlarms();
    } catch (_) {
      pending = const <PendingAlarm>[];
    }

    // Ours = pending notifications whose payload decodes. Snoozed re-rings
    // are tracked separately: they are never adopted as the plan entry, but
    // they are cancelled when their item is done or deleted. Everything else
    // (test notifications, alarms from other features) is left alone but
    // its id stays reserved.
    final oursByKey = <String, List<PendingAlarm>>{};
    final snoozedByKey = <String, List<PendingAlarm>>{};
    final foreignIds = <int>{};
    for (final p in pending) {
      final payload = decodeReminderPayload(p.payload);
      if (payload == null) {
        foreignIds.add(p.id);
      } else if (payload.snoozed) {
        snoozedByKey.putIfAbsent(payload.key, () => []).add(p);
        foreignIds.add(p.id);
      } else {
        oursByKey.putIfAbsent(payload.key, () => []).add(p);
      }
    }

    final planKeys = {for (final p in plan) p.key};
    final modeChanged =
        previousExactAllowed != null && previousExactAllowed != exactAllowed;
    final usedIds = <int>{...foreignIds};
    final toCancel = <int>[];
    final toSchedule = <AlarmRequest>[];
    final newItems = <PlannedReminder>[];
    var kept = 0;
    var scheduled = 0;
    var rescheduled = 0;
    var dropped = 0;

    // First: planned items, soonest first as the plan is already sorted.
    for (final p in plan) {
      if (!p.ringAtUtc.isAfter(now)) {
        dropped++;
        continue;
      }
      final matches = oursByKey[p.key];
      if (matches != null && matches.isNotEmpty) {
        final current = matches.first;
        // Duplicates of the same key beyond the first are always cancelled.
        for (final extra in matches.skip(1)) {
          toCancel.add(extra.id);
        }
        final payload = decodeReminderPayload(current.payload);
        final unchanged =
            !modeChanged &&
            payload != null &&
            payload.ringAtMillis == p.ringAtUtc.millisecondsSinceEpoch &&
            current.title == p.title;
        if (unchanged) {
          kept++;
          usedIds.add(current.id);
          continue;
        }
        // Changed: reuse the id so identity stays stable.
        toCancel.add(current.id);
        toSchedule.add(_request(p, current.id, exactAllowed));
        usedIds.add(current.id);
        rescheduled++;
        continue;
      }
      // New item: id assigned in the second pass, in key order, so ids do
      // not depend on plan order.
      newItems.add(p);
    }

    // Ours but no longer planned -> cancel. A key that is still "active"
    // (the item lives, only this occurrence's time passed) keeps its
    // snoozed re-ring and any shown notification; a retired key (done or
    // deleted item) loses everything, including the id a fired notification
    // would have been shown under. Candidate ids are not pending alarms,
    // so they are cancelled but not counted in [SyncReport.cancelled].
    final shownCandidates = <int>{};
    void cancelRetired(String key) {
      shownCandidates.add(ReminderScheduler.stableId(key));
      shownCandidates.add(ReminderScheduler.stableId('$key:snz'));
    }

    for (final entry in oursByKey.entries) {
      if (!planKeys.contains(entry.key)) {
        for (final p in entry.value) {
          toCancel.add(p.id);
        }
        if (!activeKeys.contains(entry.key)) cancelRetired(entry.key);
      }
    }
    for (final entry in snoozedByKey.entries) {
      if (!planKeys.contains(entry.key) && !activeKeys.contains(entry.key)) {
        for (final p in entry.value) {
          toCancel.add(p.id);
        }
        cancelRetired(entry.key);
      }
    }

    // Second pass: brand-new items get probed ids in key order.
    newItems.sort((a, b) => a.key.compareTo(b.key));
    for (final p in newItems) {
      var id = stableId(p.key);
      while (usedIds.contains(id)) {
        id = (id + 1) & 0x3fffffff;
        if (id == 0) id = 1;
      }
      usedIds.add(id);
      toSchedule.add(_request(p, id, exactAllowed));
      scheduled++;
    }

    var failed = 0;
    for (final id in {...toCancel, ...shownCandidates}) {
      try {
        await gateway.cancelAlarm(id);
      } catch (_) {
        failed++;
      }
    }
    // One alarm the OS refuses must not stop the others.
    for (final request in toSchedule) {
      try {
        await gateway.scheduleAlarm(request);
      } catch (_) {
        failed++;
      }
    }

    return SyncReport(
      kept: kept,
      scheduled: scheduled,
      rescheduled: rescheduled,
      cancelled: toCancel.length,
      dropped: dropped,
      failed: failed,
      exactAllowed: exactAllowed,
    );
  }
}
