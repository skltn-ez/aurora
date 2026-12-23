// Long-gap nudges: the first reminder at least three gaps after the day's
// last log says so instead of its usual text. No new notifications are
// planned.
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

class _Gateway implements AlarmGateway {
  final scheduled = <AlarmRequest>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => <PendingAlarm>[];

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async =>
      scheduled.add(request);

  @override
  Future<void> cancelAlarm(int id) async {}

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

void main() {
  setUpAll(ensureTimeZonesInitialized);

  AppClock clockAt(DateTime utc) => AppClock(clock: () => utc);

  HabitReminderItem habit(
    String day, {
    int every = 60,
    bool gapNudge = true,
    bool atMost = false,
    bool done = false,
    String note = '',
    DateTime? lastLog,
  }) => HabitReminderItem(
    id: 'h',
    name: 'Water',
    day: day,
    reminderMinutes: 8 * 60,
    everyMinutes: every,
    untilMinutes: 22 * 60,
    gapNudge: gapNudge,
    atMost: atMost,
    done: done,
    note: note,
    lastLogAtUtc: lastLog,
  );

  PlannedReminder at(List<PlannedReminder> plan, String day, int minute) =>
      plan.firstWhere((PlannedReminder p) => p.key == 'habit:h:$day:$minute');

  test('the first reminder 3 hours after the first one says so', () {
    final DateTime now = DateTime.utc(2025, 12, 22, 7);
    final plan = planReminders(
      ctx: clockAt(now),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[habit('2025-12-22')],
    );

    expect(plan, hasLength(15));
    expect(at(plan, '2025-12-22', 480).body, contains('8:00 am'));
    expect(at(plan, '2025-12-22', 600).body, contains('10:00 am'));
    expect(
      at(plan, '2025-12-22', 660).body,
      "You haven't logged this for 3 hours. You wanted it every hour.",
    );
    // Later reminders in the same gap keep the usual text.
    expect(at(plan, '2025-12-22', 720).body, contains('12:00 pm'));
  });

  test('a log moves the gap text: 8:30 log means 12:00 says so', () {
    final DateTime now = DateTime.utc(2025, 12, 22, 7);
    final plan = planReminders(
      ctx: clockAt(now),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[
        habit('2025-12-22', lastLog: DateTime.utc(2025, 12, 22, 8, 30)),
      ],
    );

    expect(at(plan, '2025-12-22', 660).body, contains('11:00 am'));
    expect(
      at(plan, '2025-12-22', 720).body,
      contains("You haven't logged this for 3 hours"),
    );
    expect(at(plan, '2025-12-22', 780).body, contains('1:00 pm'));
  });

  test('a log before the first reminder counts from the first one', () {
    final plan = planReminders(
      ctx: clockAt(DateTime.utc(2025, 12, 22, 7)),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[
        habit('2025-12-22', lastLog: DateTime.utc(2025, 12, 22, 6)),
      ],
    );
    expect(at(plan, '2025-12-22', 540).body, contains('9:00 am'));
    expect(at(plan, '2025-12-22', 660).body, contains("haven't logged this"));
  });

  test('the note follows on a new line', () {
    final plan = planReminders(
      ctx: clockAt(DateTime.utc(2025, 12, 22, 7)),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[
        habit('2025-12-22', note: 'cut my caffeine to 2 cups a day'),
      ],
    );
    expect(
      at(plan, '2025-12-22', 660).body,
      "You haven't logged this for 3 hours. You wanted it every hour.\n"
      'cut my caffeine to 2 cups a day',
    );
  });

  test('every 30 minutes reads "1 hour 30 minutes"', () {
    final plan = planReminders(
      ctx: clockAt(DateTime.utc(2025, 12, 22, 7)),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[habit('2025-12-22', every: 30)],
    );
    expect(
      at(plan, '2025-12-22', 9 * 60 + 30).body,
      "You haven't logged this for 1 hour 30 minutes. You wanted it "
      'every 30 minutes.',
    );
    expect(at(plan, '2025-12-22', 9 * 60).body, contains('9:00 am'));
  });

  test('no gap text for limits, reached goals or the switch off', () {
    for (final HabitReminderItem h in <HabitReminderItem>[
      habit('2025-12-22', atMost: true),
      habit('2025-12-22', done: true),
      habit('2025-12-22', gapNudge: false),
    ]) {
      final plan = planReminders(
        ctx: clockAt(DateTime.utc(2025, 12, 22, 7)),
        settings: const ReminderSettings(),
        habits: <HabitReminderItem>[h],
      );
      expect(
        plan.where((PlannedReminder p) => p.body.contains("haven't logged")),
        isEmpty,
      );
    }
  });

  test('every future day gets its own gap text', () {
    final plan = planReminders(
      ctx: clockAt(DateTime.utc(2025, 12, 22, 7)),
      settings: const ReminderSettings(),
      habits: <HabitReminderItem>[habit('2025-12-23')],
    );
    expect(at(plan, '2025-12-23', 660).body, contains("haven't logged this"));
    expect(at(plan, '2025-12-23', 600).body, contains('10:00 am'));
  });

  group('sync and Done', () {
    late AuroraDatabase db;
    late AppClock ctx;
    late HabitRepository habits;
    late _Gateway gateway;

    setUp(() async {
      db = AuroraDatabase.memory();
      ctx = clockAt(DateTime.utc(2025, 12, 22, 7));
      habits = HabitRepository(db, ctx);
      gateway = _Gateway();
    });

    tearDown(() => db.close());

    String bodyOf(Habit habit, int minute) => gateway.scheduled
        .map((AlarmRequest r) => decodeReminderPayload(r.payload)!)
        .firstWhere(
          (ReminderPayload p) =>
              p.key == 'habit:${habit.id}:2025-12-22:$minute',
        )
        .body;

    test('a new log becomes a new plan without extra notifications', () async {
      final Habit habit = await habits.createHabit(
        name: 'Water',
        kind: 'count',
        goal: 8,
        unit: 'glasses',
        reminderMinutes: 8 * 60,
        reminderEveryMinutes: 60,
        reminderUntilMinutes: 22 * 60,
        gapNudge: true,
      );
      final ReminderSync sync = ReminderSync(
        db: db,
        ctx: ctx,
        gateway: gateway,
      );
      addTearDown(sync.dispose);
      await sync.sync();
      // No extra notifications: just the 15 daily reminders for each future
      // day in the plan's window.
      expect(gateway.scheduled, hasLength(225));
      expect(bodyOf(habit, 660), contains("haven't logged"));

      ctx = clockAt(DateTime.utc(2025, 12, 22, 8, 30));
      habits = HabitRepository(db, ctx);
      await habits.adjustCount(habit.id, '2025-12-22', 1);
      gateway.scheduled.clear();
      final ReminderSync again = ReminderSync(
        db: db,
        ctx: ctx,
        gateway: gateway,
      );
      addTearDown(again.dispose);
      await again.sync();
      // 9:00 through 22:00 today plus the 14 future days.
      expect(again.lastReport?.scheduled, 224);
      expect(bodyOf(habit, 660), contains('11:00 am'));
      expect(bodyOf(habit, 720), contains("haven't logged"));
    });

    test('Done on a limit habit logs one, never the whole goal', () async {
      final Habit habit = await habits.createHabit(
        name: 'Coffee',
        kind: 'count',
        goal: 2,
        unit: 'cups',
        atMost: true,
        reminderMinutes: 9 * 60,
      );
      await handleReminderAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: ReminderActions.done,
          payload: reminderPayload(
            PlannedReminder(
              key: 'habit:${habit.id}:2025-12-22',
              kind: ReminderKind.habit,
              refId: habit.id,
              day: '2025-12-22',
              title: habit.name,
              body: '',
              ringAtUtc: DateTime.utc(2025, 12, 22, 9),
              zone: 'UTC',
              snoozeLabel: 'Snooze 10 min',
              automatic: false,
            ),
          ),
        ),
        db: db,
        ctx: ctx,
      );
      final HabitEntry entry = (await habits.entryOn(habit.id, '2025-12-22'))!;
      expect(entry.value, 1);
    });
  });
}
