import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

/// An in-memory AlarmGateway that records what the scheduler asked for and
/// answers pendingAlarms like the OS would.
class FakeGateway implements AlarmGateway {
  final pending = <PendingAlarm>[];
  final scheduled = <AlarmRequest>[];
  final cancelled = <int>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => List.of(pending);

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    // The OS replaces a pending notification that reuses an id.
    pending.removeWhere((p) => p.id == request.id);
    pending.add(
      PendingAlarm(
        id: request.id,
        title: request.title,
        payload: request.payload,
      ),
    );
    scheduled.add(request);
  }

  @override
  Future<void> cancelAlarm(int id) async {
    cancelled.add(id);
    pending.removeWhere((p) => p.id == id);
  }

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) async {}
}

PlannedReminder planned(
  String key,
  DateTime ringAt, {
  String title = 'Task',
  String refId = 'r1',
  ReminderKind kind = ReminderKind.task,
}) => PlannedReminder(
  key: key,
  kind: kind,
  refId: refId,
  day: '2025-12-23',
  title: title,
  body: 'Tue, 23 Dec, 9:00 am',
  ringAtUtc: ringAt,
  zone: 'UTC',
  snoozeLabel: 'Snooze 10 min',
  automatic: false,
);

/// Seed the fake with what a previous sync would have left behind.
PendingAlarm asPending(PlannedReminder p, {int? id}) => PendingAlarm(
  id: id ?? ReminderScheduler.stableId(p.key),
  title: p.title,
  payload: reminderPayload(p),
);

void main() {
  final now = DateTime.utc(2025, 12, 22, 12);
  final at = DateTime.utc(2025, 12, 23, 9);

  group('first sync', () {
    test('schedules every planned reminder with a stable id', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final plan = [planned('task:a:2025-12-23', at)];

      final report = await scheduler.sync(plan, now: now, exactAllowed: true);

      expect(report.scheduled, 1);
      expect(report.kept, 0);
      expect(report.cancelled, 0);
      expect(report.dropped, 0);
      expect(report.exactAllowed, isTrue);
      final req = gateway.scheduled.single;
      expect(req.id, ReminderScheduler.stableId('task:a:2025-12-23'));
      expect(req.ringAtUtc, at);
      expect(req.exact, isTrue);
      expect(req.snoozeLabel, 'Snooze 10 min');
      expect(decodeReminderPayload(req.payload)?.key, 'task:a:2025-12-23');
    });

    test('stableId is deterministic and in range', () {
      final a = ReminderScheduler.stableId('task:x:2025-12-23');
      expect(ReminderScheduler.stableId('task:x:2025-12-23'), a);
      expect(a, greaterThan(0));
      expect(a, lessThanOrEqualTo(0x3fffffff));
      expect(ReminderScheduler.stableId('habit:y:2025-12-24'), isNot(a));
    });
  });

  group('unchanged plans', () {
    test('a second identical sync keeps everything, changes nothing', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final plan = [
        planned('task:a:2025-12-23', at),
        planned('habit:h:2025-12-24', at.add(const Duration(days: 1))),
      ];
      await scheduler.sync(plan, now: now, exactAllowed: true);
      gateway.scheduled.clear();
      gateway.cancelled.clear();

      final report = await scheduler.sync(plan, now: now, exactAllowed: true);

      expect(report.kept, 2);
      expect(report.scheduled, 0);
      expect(report.rescheduled, 0);
      expect(report.cancelled, 0);
      expect(gateway.scheduled, isEmpty);
      expect(gateway.cancelled, isEmpty);
    });

    test('order changes in the plan do not cause churn', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final a = planned('task:a:2025-12-23', at);
      final b = planned('task:b:2025-12-23', at.add(const Duration(hours: 1)));
      await scheduler.sync([a, b], now: now, exactAllowed: true);
      gateway.scheduled.clear();

      final report = await scheduler.sync([b, a], now: now, exactAllowed: true);
      expect(report.kept, 2);
      expect(gateway.scheduled, isEmpty);
    });
  });

  group('diffs', () {
    test('a changed time reschedules on the same id', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final key = 'task:a:2025-12-23';
      await scheduler.sync([planned(key, at)], now: now, exactAllowed: true);
      gateway.scheduled.clear();
      gateway.cancelled.clear();

      final moved = at.add(const Duration(minutes: 30));
      final report = await scheduler.sync(
        [planned(key, moved)],
        now: now,
        exactAllowed: true,
      );

      expect(report.rescheduled, 1);
      expect(report.kept, 0);
      expect(gateway.cancelled, [ReminderScheduler.stableId(key)]);
      expect(gateway.scheduled.single.id, ReminderScheduler.stableId(key));
      expect(gateway.scheduled.single.ringAtUtc, moved);
    });

    test(
      'a changed title reschedules even when the time is the same',
      () async {
        final gateway = FakeGateway();
        final scheduler = ReminderScheduler(gateway);
        final key = 'task:a:2025-12-23';
        await scheduler.sync([planned(key, at)], now: now, exactAllowed: true);
        gateway.scheduled.clear();

        final report = await scheduler.sync(
          [planned(key, at, title: 'Renamed')],
          now: now,
          exactAllowed: true,
        );
        expect(report.rescheduled, 1);
        expect(gateway.scheduled.single.title, 'Renamed');
      },
    );

    test('removing an item cancels its alarm', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final plan = [
        planned('task:a:2025-12-23', at),
        planned('task:b:2025-12-23', at),
      ];
      await scheduler.sync(plan, now: now, exactAllowed: true);
      gateway.scheduled.clear();
      gateway.cancelled.clear();

      final report = await scheduler.sync(
        [plan.first],
        now: now,
        exactAllowed: true,
      );
      expect(report.cancelled, 1);
      // The pending alarm id plus the shown-notification candidates.
      expect(
        gateway.cancelled,
        contains(ReminderScheduler.stableId('task:b:2025-12-23')),
      );
    });

    test('items already past are dropped, not scheduled', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final report = await scheduler.sync(
        [
          planned(
            'task:a:2025-12-23',
            now.subtract(const Duration(minutes: 1)),
          ),
        ],
        now: now,
        exactAllowed: true,
      );
      expect(report.dropped, 1);
      expect(report.scheduled, 0);
      expect(gateway.scheduled, isEmpty);
    });
  });

  group('foreign pending alarms', () {
    test(
      'snoozed re-rings and garbage are left alone but reserve their ids',
      () async {
        final gateway = FakeGateway();
        final scheduler = ReminderScheduler(gateway);
        // A snooze re-ring: decodes but marked snz.
        final snoozed = planned('task:a:2025-12-23', at);
        gateway.pending.add(
          PendingAlarm(
            id: 4242,
            title: 'Task',
            payload: reminderPayload(snoozed, snoozed: true),
          ),
        );
        // Something that is not ours at all.
        gateway.pending.add(const PendingAlarm(id: 7, payload: 'not json'));
        gateway.pending.add(const PendingAlarm(id: 8));

        final plan = [planned('task:b:2025-12-23', at)];
        // The snoozed item's occurrence elapsed but the item is still
        // alive, so its re-ring must survive the sync.
        final report = await scheduler.sync(
          plan,
          now: now,
          exactAllowed: true,
          activeKeys: {'task:a:2025-12-23'},
        );

        expect(report.scheduled, 1);
        expect(report.cancelled, 0);
        // Foreign ids survive.
        expect(gateway.pending.map((p) => p.id), containsAll([4242, 7, 8]));
        expect(gateway.cancelled, isEmpty);
      },
    );

    test(
      'a foreign alarm occupying stableId pushes the new id forward',
      () async {
        final gateway = FakeGateway();
        final scheduler = ReminderScheduler(gateway);
        final key = 'task:a:2025-12-23';
        final wanted = ReminderScheduler.stableId(key);
        gateway.pending.add(PendingAlarm(id: wanted, payload: 'junk'));

        await scheduler.sync([planned(key, at)], now: now, exactAllowed: true);

        final req = gateway.scheduled.single;
        var expected = (wanted + 1) & 0x3fffffff;
        if (expected == 0) expected = 1;
        expect(req.id, isNot(wanted));
        expect(req.id, expected);
      },
    );

    test('duplicate pending entries for one key collapse to one', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final p = planned('task:a:2025-12-23', at);
      gateway.pending.addAll([asPending(p, id: 100), asPending(p, id: 101)]);

      final report = await scheduler.sync([p], now: now, exactAllowed: true);

      expect(report.kept, 1);
      expect(report.cancelled, 1);
      expect(gateway.cancelled, contains(101));
    });
  });

  group('exact alarm fallback', () {
    test('exactAllowed=false schedules everything inexact', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final report = await scheduler.sync(
        [planned('task:a:2025-12-23', at)],
        now: now,
        exactAllowed: false,
      );
      expect(report.exactAllowed, isFalse);
      expect(gateway.scheduled.single.exact, isFalse);
    });
  });

  group('payloads', () {
    test('round-trips every field', () {
      final p = planned('task:a:2025-12-23', at, refId: 'abc');
      final decoded = decodeReminderPayload(reminderPayload(p));
      expect(decoded, isNotNull);
      expect(decoded!.key, p.key);
      expect(decoded.kind, ReminderKind.task);
      expect(decoded.refId, 'abc');
      expect(decoded.day, p.day);
      expect(decoded.title, p.title);
      expect(decoded.body, p.body);
      expect(decoded.ringAtMillis, at.millisecondsSinceEpoch);
      expect(decoded.snoozed, isFalse);
    });

    test('decode rejects garbage and foreign payloads', () {
      expect(decodeReminderPayload(null), isNull);
      expect(decodeReminderPayload(''), isNull);
      expect(decodeReminderPayload('not json'), isNull);
      expect(decodeReminderPayload('{"v":1}'), isNull);
      expect(
        decodeReminderPayload(
          '{"key":"k","id":"i","d":"2025-01-01","k":"x","at":1}',
        ),
        isNull,
      );
      // The "Test it" notification payload.
      expect(decodeReminderPayload('{"v":1,"test":true}'), isNull);
    });

    test('snooze payload marks snz and carries the new fire time', () {
      final p = planned('task:a:2025-12-23', at);
      final decoded = decodeReminderPayload(reminderPayload(p));
      final later = at.add(const Duration(minutes: 10));
      final snoozed = decodeReminderPayload(
        snoozeReminderPayload(
          decoded!,
          ringAtMillis: later.millisecondsSinceEpoch,
        ),
      );
      expect(snoozed!.snoozed, isTrue);
      expect(snoozed.ringAtMillis, later.millisecondsSinceEpoch);
      expect(snoozed.key, p.key);
      expect(snoozed.refId, 'r1');
    });
  });

  group('failures', () {
    test('one alarm that fails to schedule does not stop the others', () async {
      final gateway = _FailingGateway(
        failIds: {ReminderScheduler.stableId('task:b:2025-12-23')},
      );
      final scheduler = ReminderScheduler(gateway);
      final report = await scheduler.sync(
        [
          planned('task:a:2025-12-23', at),
          planned('task:b:2025-12-23', at),
          planned('task:c:2025-12-23', at),
        ],
        now: now,
        exactAllowed: true,
      );
      expect(report.scheduled, 3);
      expect(report.failed, 1);
      // a and c still reached the OS.
      expect(
        gateway.pending.map((p) => p.id),
        containsAll([
          ReminderScheduler.stableId('task:a:2025-12-23'),
          ReminderScheduler.stableId('task:c:2025-12-23'),
        ]),
      );
    });
  });

  group('done or deleted items', () {
    test('a retired key loses its snoozed re-ring and shown id', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final key = 'task:a:2025-12-23';
      final p = planned(key, at);
      // The main alarm already fired (gone from pending); only the snoozed
      // re-ring is still scheduled.
      final decoded = decodeReminderPayload(reminderPayload(p))!;
      gateway.pending.add(
        PendingAlarm(
          id: 777,
          title: p.title,
          payload: snoozeReminderPayload(
            decoded,
            ringAtMillis: at
                .add(const Duration(minutes: 10))
                .millisecondsSinceEpoch,
          ),
        ),
      );

      final report = await scheduler.sync(
        const [],
        now: now,
        exactAllowed: true,
      );

      expect(report.cancelled, 1);
      expect(gateway.cancelled, contains(777));
      // The id the fired notification was shown under is cancelled too.
      expect(gateway.cancelled, contains(ReminderScheduler.stableId(key)));
      expect(
        gateway.cancelled,
        contains(ReminderScheduler.stableId('$key:snz')),
      );
      expect(gateway.pending, isEmpty);
    });

    test('an active key keeps its snoozed re-ring', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final key = 'task:a:2025-12-23';
      final p = planned(key, at);
      final decoded = decodeReminderPayload(reminderPayload(p))!;
      gateway.pending.add(
        PendingAlarm(
          id: 777,
          title: p.title,
          payload: snoozeReminderPayload(
            decoded,
            ringAtMillis: at
                .add(const Duration(minutes: 10))
                .millisecondsSinceEpoch,
          ),
        ),
      );

      await scheduler.sync(
        const [],
        now: now,
        exactAllowed: true,
        activeKeys: {key},
      );

      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending.single.id, 777);
    });
  });

  group('exact alarm mode changes', () {
    test('a mode change re-sets every kept alarm', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final plan = [planned('task:a:2025-12-23', at)];
      await scheduler.sync(plan, now: now, exactAllowed: true);
      gateway.scheduled.clear();
      gateway.cancelled.clear();

      final report = await scheduler.sync(
        plan,
        now: now,
        exactAllowed: false,
        previousExactAllowed: true,
      );

      expect(report.kept, 0);
      expect(report.rescheduled, 1);
      expect(gateway.scheduled.single.exact, isFalse);
    });

    test('same mode keeps alarms untouched', () async {
      final gateway = FakeGateway();
      final scheduler = ReminderScheduler(gateway);
      final plan = [planned('task:a:2025-12-23', at)];
      await scheduler.sync(plan, now: now, exactAllowed: true);
      gateway.scheduled.clear();

      final report = await scheduler.sync(
        plan,
        now: now,
        exactAllowed: true,
        previousExactAllowed: true,
      );
      expect(report.kept, 1);
      expect(gateway.scheduled, isEmpty);
    });
  });
}

/// A FakeGateway that refuses to schedule specific ids.
class _FailingGateway extends FakeGateway {
  _FailingGateway({required this.failIds});

  final Set<int> failIds;

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    if (failIds.contains(request.id)) {
      throw StateError('OS refused ${request.id}');
    }
    await super.scheduleAlarm(request);
  }
}
