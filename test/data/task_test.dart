import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9)); // a Monday
  });

  tearDown(() => env.close());

  test('createTask stores wall time, zone and reminder fields', () async {
    final task = await env.tasks.createTask(
      title: 'Water plants',
      day: '2025-12-22',
      timeMinutes: 540,
      timeZone: 'Asia/Kathmandu',
      reminderLeadMinutes: 10,
      repeat: 'day',
    );
    expect(task.title, 'Water plants');
    expect(task.day, '2025-12-22');
    expect(task.timeMinutes, 540);
    expect(task.timeZone, 'Asia/Kathmandu');
    expect(task.reminderLeadMinutes, 10);
    expect(task.repeat, 'day');
    expect(task.done, isFalse);
    expect(task.id, isNotEmpty);
  });

  test('repeating task expands occurrences across month end', () async {
    await env.tasks.createTask(
      title: 'Daily standup',
      day: '2025-01-30',
      repeat: 'day',
    );
    final occ = await env.tasks.occurrencesBetween('2025-01-30', '2025-02-02');
    expect(occ.map((o) => o.day), [
      '2025-01-30',
      '2025-01-31',
      '2025-02-01',
      '2025-02-02',
    ]);
    expect(occ.every((o) => o.repeats), isTrue);
  });

  test('weekday repeat skips weekends, weekly hits anchor weekday', () async {
    await env.tasks.createTask(
      title: 'Gym',
      day: '2025-01-30', // Thursday anchor
      repeat: 'weekday',
    );
    await env.tasks.createTask(
      title: 'Rent call',
      day: '2025-01-30', // Thursday anchor
      repeat: 'week',
    );
    final occ = await env.tasks.occurrencesBetween('2025-01-30', '2025-02-10');
    final gym = occ.where((o) => o.task.title == 'Gym').map((o) => o.day);
    final rent = occ
        .where((o) => o.task.title == 'Rent call')
        .map((o) => o.day);
    expect(gym, [
      '2025-01-30',
      '2025-01-31',
      '2025-02-03',
      '2025-02-04',
      '2025-02-05',
      '2025-02-06',
      '2025-02-07',
      '2025-02-10',
    ]);
    expect(rent, ['2025-01-30', '2025-02-06']);
  });

  test('per-occurrence completion only marks that day', () async {
    final task = await env.tasks.createTask(
      title: 'Stretch',
      day: '2025-12-20',
      repeat: 'day',
    );
    await env.tasks.setDone(task.id, '2025-12-21', true);
    var occ = await env.tasks.occurrencesBetween('2025-12-20', '2025-12-22');
    expect(occ.firstWhere((o) => o.day == '2025-12-21').done, isTrue);
    expect(occ.firstWhere((o) => o.day == '2025-12-20').done, isFalse);
    expect(occ.firstWhere((o) => o.day == '2025-12-22').done, isFalse);

    await env.tasks.setDone(task.id, '2025-12-21', false);
    occ = await env.tasks.occurrencesBetween('2025-12-20', '2025-12-22');
    expect(occ.every((o) => !o.done), isTrue);
  });

  test('one-off done flag, overdue list and next timed task', () async {
    final late = await env.tasks.createTask(
      title: 'Call bank',
      day: '2025-12-20', // three days ago, not done -> overdue
    );
    final timed = await env.tasks.createTask(
      title: 'Standup',
      day: '2025-12-22',
      timeMinutes: 540,
    );
    final someday = await env.tasks.createTask(
      title: 'Someday',
      day: '2025-12-25',
    );

    final open = await env.tasks.watchOpen().first;
    expect(open.map((o) => o.task.id), contains(late.id));
    // Today's unfinished tasks are still "open".
    expect(open.map((o) => o.task.id), contains(timed.id));
    // A future task is not.
    expect(open.map((o) => o.task.id), isNot(contains(someday.id)));

    final next = await env.tasks.watchNext().first;
    expect(next?.task.id, timed.id);
    expect(next?.timeMinutes, 540);

    await env.tasks.setDone(late.id, '2025-12-20', true);
    final openAfter = await env.tasks.watchOpen().first;
    expect(openAfter.map((o) => o.task.id), isNot(contains(late.id)));
  });

  test('watchDay re-emits when a completion changes', () async {
    final task = await env.tasks.createTask(
      title: 'Piano',
      day: '2025-12-22',
      repeat: 'day',
    );
    final updated = await nextEmission(
      env.tasks.watchDay('2025-12-22'),
      () => env.tasks.setDone(task.id, '2025-12-22', true),
    );
    expect(updated.single.done, isTrue);
  });

  test('updateTask edits fields and deleteTask removes occurrences', () async {
    final task = await env.tasks.createTask(
      title: 'Old title',
      day: '2025-12-22',
      timeMinutes: 600,
    );
    final renamed = task.copyWith(
      title: 'New title',
      timeMinutes: const Value<int?>(660),
      updatedAtUtc: task.updatedAtUtc,
    );
    await env.tasks.updateTask(renamed);
    var occ = await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22');
    expect(occ.single.task.title, 'New title');
    expect(occ.single.task.timeMinutes, 660);

    await env.tasks.deleteTask(task.id);
    occ = await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22');
    expect(occ, isEmpty);
  });
}
