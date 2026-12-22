import 'package:flutter_test/flutter_test.dart';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/steps/steps.dart';

import '../../data/helpers.dart';
import 'helpers.dart';

void main() {
  late Env env;
  late FakeStepsNative native;
  late StepsSync sync;

  // Env clock: 2025-12-22 09:00 UTC, so today is 2025-12-22.
  final nowMs = DateTime.utc(2025, 12, 22, 9).millisecondsSinceEpoch;
  final today = '2025-12-22';

  StepCounterReading reading(int count, {int? bootOffsetHours}) =>
      StepCounterReading(
        available: true,
        countSinceBoot: count,
        elapsedRealtimeMs: (bootOffsetHours ?? 3) * 3600000,
        bootTimeUtcMs: nowMs - (bootOffsetHours ?? 3) * 3600000,
      );

  setUp(() {
    env = Env();
    native = FakeStepsNative();
    sync = stepsSyncOf(env, native);
  });

  tearDown(() => env.close());

  test('no sensor is a normal state', () async {
    native.sensor = false;
    final r = await sync.sync();
    expect(r.available, isFalse);
    expect(r.todaySteps, 0);
  });

  test('denied permission reports and reads nothing', () async {
    native.permission = 'denied';
    native.reading = reading(5000);
    final r = await sync.sync();
    expect(r.available, isTrue);
    expect(r.permission, 'denied');
    expect(r.todaySteps, 0);
  });

  test('permission is only requested on demand', () async {
    expect(native.permissionRequested, isFalse);
    await sync.requestPermission();
    expect(native.permissionRequested, isTrue);
  });

  test('counter total becomes today steps and feeds step habits', () async {
    final habit = await env.habits.createHabit(
      name: 'Walk',
      kind: 'count',
      unit: 'steps',
      goal: 10000,
      auto: true,
    );
    // A manual habit must not be touched.
    final manual = await env.habits.createHabit(
      name: 'Manual steps',
      kind: 'count',
      unit: 'steps',
      auto: false,
    );

    // Phone booted 3h ago with 4200 steps since boot: all today.
    native.reading = reading(4200);
    final r1 = await sync.sync();
    expect(r1.available, isTrue);
    expect(r1.todaySteps, 4200);
    expect(r1.habitsFed, 1);
    expect(r1.entriesWritten, 1);
    expect((await env.habits.entryOn(habit.id, today))?.value, 4200);
    expect(await env.habits.entryOn(manual.id, today), isNull);

    // Same reading again: nothing new is written.
    final logs = await changeLogCount(env, kind: 'habit');
    final r2 = await sync.sync();
    expect(r2.entriesWritten, 0);
    expect(await changeLogCount(env, kind: 'habit'), logs);

    // More steps: the entry is updated to the new total.
    native.reading = reading(5300);
    final r3 = await sync.sync();
    expect(r3.entriesWritten, 1);
    expect((await env.habits.entryOn(habit.id, today))?.value, 5300);
  });

  test('reboot resets the counter without losing the day', () async {
    await env.habits.createHabit(
      name: 'Walk',
      kind: 'count',
      unit: 'steps',
      auto: true,
    );
    native.reading = reading(9000, bootOffsetHours: 30);
    await sync.sync(); // baseline: old boot, total spans days
    expect(await _entry(env), isNull);

    native.reading = reading(8000, bootOffsetHours: 30);
    await sync.sync(); // count went down -> reset, new total counts today
    expect((await _entry(env))?.value, 8000);

    native.reading = reading(8100, bootOffsetHours: 30);
    await sync.sync();
    expect((await _entry(env))?.value, 8100);
  });

  test('tracker state persists across sync instances', () async {
    native.reading = reading(1000);
    await sync.sync();
    // A second StepsSync (e.g. after app restart) continues the count.
    final sync2 = stepsSyncOf(env, native);
    native.reading = reading(1600);
    final r = await sync2.sync();
    expect(r.todaySteps, 1600);
  });

  test('steps from days the app was closed are not dumped on today', () async {
    final habit = await env.habits.createHabit(
      name: 'Walk',
      kind: 'count',
      unit: 'steps',
      goal: 10000,
      auto: true,
    );
    native.reading = reading(1000);
    await sync.sync();
    expect((await env.habits.entryOn(habit.id, today))?.value, 1000);

    // The app was not opened for 3 days and the counter kept running:
    // those steps cannot be placed on a day, so today stays empty.
    env.clock.advance(const Duration(days: 3));
    native.reading = reading(6000);
    final r = await sync.sync();
    expect(r.todaySteps, 0);
    expect(await env.habits.entryOn(habit.id, '2025-12-25'), isNull);
    expect((await env.habits.entryOn(habit.id, today))?.value, 1000);
  });

  test('steps recorded yesterday do not leak into today', () async {
    final habit = await env.habits.createHabit(
      name: 'Walk',
      kind: 'count',
      unit: 'steps',
      auto: true,
    );
    // First reading ever, booted today: 300 steps so far.
    native.reading = reading(300);
    await sync.sync();
    expect((await env.habits.entryOn(habit.id, today))?.value, 300);

    // Jump to tomorrow.
    env.clock.advance(const Duration(days: 1));
    native.reading = reading(500);
    await sync.sync();
    final tomorrow = '2025-12-23';
    // Delta of 200 belongs to the new day.
    expect((await env.habits.entryOn(habit.id, tomorrow))?.value, 200);
    expect((await env.habits.entryOn(habit.id, today))?.value, 300);
  });
}

Future<HabitEntry?> _entry(Env env) async {
  final habits = await env.db.select(env.db.habits).get();
  return env.habits.entryOn(habits.single.id, '2025-12-22');
}
