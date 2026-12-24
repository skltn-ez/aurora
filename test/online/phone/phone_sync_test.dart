import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/shell/table_watch.dart';
import 'package:drift/drift.dart' show QueryRow, Table, TableInfo, Variable;
import 'package:flutter_test/flutter_test.dart';

import 'phone_helpers.dart';

final class _AlarmGateway implements AlarmGateway {
  final List<AlarmRequest> scheduled = <AlarmRequest>[];

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => <PendingAlarm>[];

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

Future<PhoneOnlineAccount> _on(
  PhoneWorld world, {
  String deviceName = 'Phone A',
}) async {
  final PhoneOnlineAccount account = world.account(deviceName: deviceName);
  await account.start();
  await account.createLogin('sam@example.com', 'correct horse');
  world.server.confirm('sam@example.com');
  await account.signIn('sam@example.com', 'correct horse');
  await account.startNewCopy('a long passphrase');
  await waitUntil(
    () => account.state.stage == OnlineStage.synced,
    reason: 'first upload',
  );
  return account;
}

Future<PhoneOnlineAccount> _join(
  PhoneWorld world,
  AuroraDatabase db,
  MemoryOnlineStore store,
  String name,
) async {
  final PhoneOnlineAccount account = world.accountOn(
    db: db,
    store: store,
    deviceName: name,
  );
  await account.start();
  await account.signIn('sam@example.com', 'correct horse');
  expect(await account.unlock('a long passphrase'), isFalse);
  await account.join(replace: false);
  await waitUntil(
    () => account.state.stage == OnlineStage.synced,
    reason: '$name joined',
  );
  return account;
}

Future<bool> _taskThere(AuroraDatabase db, String id) async {
  final List<QueryRow> rows = await db
      .customSelect("SELECT 1 FROM tasks WHERE id = '$id'")
      .get();
  return rows.isNotEmpty;
}

void main() {
  test('Delete everything and putting a copy back keep syncing', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount phone = await _on(world);
    final TaskRepository tasks = TaskRepository(world.db, world.clock);
    final Task task = await tasks.createTask(
      title: 'Call the bank',
      day: world.clock.today(),
    );
    await phone.syncNow();
    final String copy = await ExportService(world.db, world.clock).exportJson();

    final AuroraDatabase otherDb = AuroraDatabase.memory();
    addTearDown(otherDb.close);
    final MemoryOnlineStore otherStore = MemoryOnlineStore();
    final PhoneOnlineAccount other = await _join(
      world,
      otherDb,
      otherStore,
      'Phone B',
    );
    expect(await _taskThere(otherDb, task.id), isTrue);

    // "Delete everything" empties the database while following is on.
    await world.db.deleteEverything();
    await phone.syncNow();
    await other.syncNow();
    expect(await _taskThere(otherDb, task.id), isFalse);

    // "Put a copy back" restores the export and marks the rows again.
    await RestoreService(world.db).restore(copy);
    await phone.syncNow();
    await other.syncNow();
    expect(await _taskThere(otherDb, task.id), isTrue);
  });

  test('a change written by the linked browser is marked and synced', () async {
    final PhoneWorld world = PhoneWorld();
    addTearDown(world.close);
    final PhoneOnlineAccount phone = await _on(world);

    final AuroraDatabase otherDb = AuroraDatabase.memory();
    addTearDown(otherDb.close);
    final MemoryOnlineStore otherStore = MemoryOnlineStore();
    final PhoneOnlineAccount other = await _join(
      world,
      otherDb,
      otherStore,
      'Phone B',
    );

    // The "Use on your computer" link runs SQL against the same database.
    final String now = world.clock.now().toUtc().toIso8601String();
    await world.db.customInsert(
      "INSERT INTO tasks (id, title, day, reminder_lead_minutes, repeat, done, "
      "source, created_at_utc, updated_at_utc) VALUES "
      "('from-browser', 'Written in the browser', ?, 0, '', 0, 'user', ?, ?)",
      variables: <Variable<Object>>[
        Variable<String>(world.clock.today()),
        Variable<String>(now),
        Variable<String>(now),
      ],
    );
    final List<QueryRow> marks = await world.db
        .customSelect(
          "SELECT dirty FROM sync_marks WHERE tbl = 'tasks' "
          "AND pk = '[\"from-browser\"]'",
        )
        .get();
    expect(marks.single.read<int>('dirty'), 1);

    await phone.syncNow();
    await other.syncNow();
    expect(await _taskThere(otherDb, 'from-browser'), isTrue);
  });

  test('a task pulled from the server plans its reminder', () async {
    final PhoneWorld world = PhoneWorld(now: DateTime.utc(2026, 12, 24, 9));
    addTearDown(world.close);
    final PhoneOnlineAccount phone = await _on(world);
    final Task task = await TaskRepository(world.db, world.clock).createTask(
      title: 'Take medicine',
      day: '2026-12-25',
      timeMinutes: 10 * 60,
      reminderLeadMinutes: 15,
    );
    await phone.syncNow();

    final AuroraDatabase otherDb = AuroraDatabase.memory();
    addTearDown(otherDb.close);
    final MemoryOnlineStore otherStore = MemoryOnlineStore();
    final _AlarmGateway gateway = _AlarmGateway();
    final ReminderSync reminders = ReminderSync(
      db: otherDb,
      ctx: world.clock,
      gateway: gateway,
    );
    addTearDown(reminders.dispose);
    final TableWatch watch = TableWatch(
      db: otherDb,
      tables: <TableInfo<Table, dynamic>>[otherDb.tasks],
      delay: const Duration(milliseconds: 5),
      onChange: () => unawaited(reminders.sync()),
    )..start();
    addTearDown(watch.stop);

    final PhoneOnlineAccount other = world.accountOn(
      db: otherDb,
      store: otherStore,
      deviceName: 'Phone B',
    );
    await other.start();
    await other.signIn('sam@example.com', 'correct horse');
    expect(await other.unlock('a long passphrase'), isFalse);
    await other.join(replace: false);
    await waitUntil(
      () => other.state.stage == OnlineStage.synced,
      reason: 'pulled',
    );

    await waitUntil(
      () => gateway.scheduled.any(
        (AlarmRequest a) => a.title.contains(task.title),
      ),
      reason: 'reminder planned after the pull',
    );
  });
}
