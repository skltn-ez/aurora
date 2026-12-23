import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory AlarmGateway for repeat-habit reminder tests.
class _FakeGateway implements AlarmGateway {
  final pending = <PendingAlarm>[];
  final scheduled = <AlarmRequest>[];
  final cancelled = <int>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => List.of(pending);

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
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

String _habitPayload({
  required String key,
  required String refId,
  required String day,
}) => jsonEncode({
  'v': 1,
  'key': key,
  'k': 'h',
  'id': refId,
  'd': day,
  't': 'Water',
  'b': '',
  'at': 1,
});

NotificationResponse _doneResponse(String payload) => NotificationResponse(
  notificationResponseType: NotificationResponseType.selectedNotificationAction,
  actionId: ReminderActions.done,
  payload: payload,
);

List<String> _scheduledKeys(_FakeGateway gateway) => [
  for (final r in gateway.scheduled) decodeReminderPayload(r.payload)!.key,
];

void main() {
  setUpAll(ensureTimeZonesInitialized);

  AppClock clockAt(DateTime utc) => AppClock(clock: () => utc);

  HabitReminderItem repeatingHabit(
    String id,
    String day, {
    int from = 8 * 60,
    int every = 60,
    int until = 22 * 60,
    bool done = false,
  }) => HabitReminderItem(
    id: id,
    name: 'Water',
    day: day,
    reminderMinutes: from,
    everyMinutes: every,
    untilMinutes: until,
    done: done,
  );

  group('repeating habit planning', () {
    test('hourly 8:00 to 22:00 plans 15 reminders with own times', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 7));
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        habits: [repeatingHabit('h', '2025-12-22')],
      );

      expect(plan, hasLength(15));
      expect(plan.map((p) => p.ringAtUtc.hour).toList(), [
        for (var h = 8; h <= 22; h++) h,
      ]);
      expect(plan.map((p) => p.key).toSet(), hasLength(15));
      expect(plan.map((p) => p.key), contains('habit:h:2025-12-22:480'));
      expect(plan.map((p) => p.key), contains('habit:h:2025-12-22:1320'));
      expect(plan.first.body, contains('8:00 am'));
      expect(plan.last.body, contains('10:00 pm'));
    });

    test('only future reminders of today are planned', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 12, 30));
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        habits: [repeatingHabit('h', '2025-12-22')],
      );

      expect(plan, hasLength(10)); // 13:00 through 22:00
      expect(plan.first.ringAtUtc, DateTime.utc(2025, 12, 22, 13));
      expect(plan.map((p) => p.key), isNot(contains('habit:h:2025-12-22:720')));
    });

    test('single habit keeps its old key', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 7));
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        habits: const [
          HabitReminderItem(
            id: 'h',
            name: 'Water',
            day: '2025-12-22',
            reminderMinutes: 8 * 60,
          ),
        ],
      );

      expect(plan.single.key, 'habit:h:2025-12-22');
    });

    test('a far single task survives three habits repeating every 15 min', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 7));
      final habits = <HabitReminderItem>[];
      for (final day in ['2025-12-22', '2025-12-23', '2025-12-24']) {
        for (final id in ['a', 'b', 'c']) {
          habits.add(repeatingHabit(id, day, every: 15));
        }
      }
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        tasks: const [
          TaskReminderItem(
            id: 'far',
            title: 'Far task',
            day: '2026-01-05',
            timeMinutes: 21 * 60,
          ),
        ],
        habits: habits,
      );

      expect(plan.map((p) => p.key), contains('task:far:2026-01-05'));
      expect(plan.length, lessThanOrEqualTo(reminderTotalPlanCap));
    });

    test('total is never over 400 even with many singles and repeats', () {
      final ctx = clockAt(DateTime.utc(2025, 12, 22, 7));
      final tasks = <TaskReminderItem>[
        for (var i = 0; i < 30; i++)
          TaskReminderItem(
            id: 't$i',
            title: 'Task $i',
            day: '2025-12-22',
            timeMinutes: i, // all 00:00..00:29 are past
          ),
        for (var i = 0; i < 250; i++)
          TaskReminderItem(
            id: 's$i',
            title: 'Single $i',
            day: '2025-12-23',
            timeMinutes: 8 * 60,
          ),
      ];
      final habits = <HabitReminderItem>[
        for (final day in [
          '2025-12-22',
          '2025-12-23',
          '2025-12-24',
          '2025-12-25',
        ])
          for (final id in ['a', 'b', 'c']) repeatingHabit(id, day, every: 15),
      ];
      final plan = planReminders(
        ctx: ctx,
        settings: const ReminderSettings(),
        tasks: tasks,
        habits: habits,
      );

      expect(plan.length, reminderTotalPlanCap);
      expect(plan.length, lessThanOrEqualTo(400));
    });
  });

  group('habit reminders in sync', () {
    late AuroraDatabase db;
    late AppClock ctx;
    late _FakeGateway gateway;
    late ReminderSync sync;

    void open(DateTime now) {
      db = AuroraDatabase.memory();
      ctx = clockAt(now);
      gateway = _FakeGateway();
      sync = ReminderSync(db: db, ctx: ctx, gateway: gateway);
      addTearDown(() async {
        await sync.dispose();
        await db.close();
      });
    }

    test('ticked repeating check habit keeps reminding today', () async {
      open(DateTime.utc(2025, 12, 22, 9, 30));
      final habits = HabitRepository(db, ctx);
      final habit = await habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      const day = '2025-12-22';
      await habits.setEntry(habitId: habit.id, day: day, value: 1);

      await sync.sync();

      final todayKeys = _scheduledKeys(gateway)
          .where((k) => k.startsWith('habit:${habit.id}:$day:'))
          .toList();
      expect(todayKeys, hasLength(13)); // 10:00 through 22:00
      expect(todayKeys, contains('habit:${habit.id}:$day:600'));
      expect(todayKeys, contains('habit:${habit.id}:$day:1320'));
    });

    test('repeating count habit stops for the day at its goal', () async {
      open(DateTime.utc(2025, 12, 22, 9, 30));
      final habits = HabitRepository(db, ctx);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      const day = '2025-12-22';
      await habits.setEntry(habitId: habit.id, day: day, value: 8);

      await sync.sync();

      final keys = _scheduledKeys(gateway);
      expect(
        keys.where((k) => k.startsWith('habit:${habit.id}:$day:')),
        isEmpty,
      );
      // Tomorrow is still planned.
      expect(keys, contains('habit:${habit.id}:2025-12-23:480'));
    });

    test('Done adds one share twice for a repeating count habit', () async {
      open(DateTime.utc(2025, 12, 22, 9));
      final habits = HabitRepository(db, ctx);
      final habit = await habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      const day = '2025-12-22';

      await handleReminderAction(
        _doneResponse(
          _habitPayload(
            key: 'habit:${habit.id}:$day:480',
            refId: habit.id,
            day: day,
          ),
        ),
        db: db,
        ctx: ctx,
      );
      expect((await habits.entryOn(habit.id, day))?.value, 1);

      await handleReminderAction(
        _doneResponse(
          _habitPayload(
            key: 'habit:${habit.id}:$day:540',
            refId: habit.id,
            day: day,
          ),
        ),
        db: db,
        ctx: ctx,
      );
      expect((await habits.entryOn(habit.id, day))?.value, 2);
    });

    test('changing the gap removes the old alarms', () async {
      open(DateTime.utc(2025, 12, 22, 7));
      final habits = HabitRepository(db, ctx);
      final habit = await habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
      );
      const day = '2025-12-22';
      await sync.sync();
      final oldKey = 'habit:${habit.id}:$day:540';
      expect(_scheduledKeys(gateway), contains(oldKey));

      gateway.scheduled.clear();
      gateway.cancelled.clear();

      await habits.updateHabit(
        habit.copyWith(reminderEveryMinutes: const Value<int?>(90)),
      );
      await sync.sync();

      final keys = _scheduledKeys(gateway);
      expect(keys, contains('habit:${habit.id}:$day:570'));
      expect(keys, isNot(contains(oldKey)));
      expect(gateway.cancelled, contains(ReminderScheduler.stableId(oldKey)));
    });
  });
}
