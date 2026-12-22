import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory AlarmGateway for reminder sync tests.
class _FakeGateway implements AlarmGateway {
  final scheduled = <AlarmRequest>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => const [];

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    scheduled.add(request);
  }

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
  test('sample tasks/habits plan no alarm while user items still do', () async {
    final db = AuroraDatabase.memory();
    addTearDown(db.close);
    final ctx = AppClock(clock: () => DateTime.utc(2026, 6, 15, 7));
    final gateway = _FakeGateway();
    final sync = ReminderSync(db: db, ctx: ctx, gateway: gateway);
    addTearDown(sync.dispose);

    // Add sample data (includes timed tasks and habits).
    await SampleData(db, ctx).add();

    // Add a real user task and a real user habit with a reminder.
    final tasks = TaskRepository(db, ctx);
    final habits = HabitRepository(db, ctx);
    final userTask = await tasks.createTask(
      title: 'User task',
      day: '2026-06-15',
      timeMinutes: 10 * 60,
    );
    final userHabit = await habits.createHabit(
      name: 'User habit',
      kind: 'check',
      reminderMinutes: 11 * 60,
    );

    final report = await sync.sync();
    expect(report.scheduled, greaterThan(0));

    final keys = gateway.scheduled.map((r) {
      final p = jsonDecode(r.payload) as Map<String, dynamic>;
      return p['key'] as String;
    }).toList();

    // User items are scheduled.
    expect(keys.any((k) => k.contains(userTask.id)), isTrue);
    expect(keys.any((k) => k.contains(userHabit.id)), isTrue);

    // No sample item is scheduled.
    expect(keys.any((k) => k.contains('sample-')), isFalse);
  });
}
