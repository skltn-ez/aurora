import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;
  late TimerRepository timers;
  const m = Duration(minutes: 1);

  setUp(() {
    env = Env();
    timers = TimerRepository(env.db, env.ctx);
  });
  tearDown(() => env.close());

  test('counts down by the clock and finishes without a write', () async {
    final t = await timers.start(length: m * 20, name: ' Microwave  oven ');
    expect(t.name, 'Microwave oven');
    env.clock.advance(m * 5);
    expect((await timers.byId(t.id))!.leftAt(env.clock.now), m * 15);
    final rows = (await env.db.select(env.db.changeLogs).get()).length;
    env.clock.advance(m * 15);
    final done = (await timers.byId(t.id))!;
    expect(done.phaseAt(env.clock.now), TimerPhase.finished);
    expect(done.leftAt(env.clock.now), Duration.zero);
    expect((await env.db.select(env.db.changeLogs).get()).length, rows);
  });

  test('starts from the moment it was asked for', () async {
    final asked = env.clock.now;
    env.clock.advance(const Duration(seconds: 4));
    final t = await timers.start(length: m, from: asked);
    expect(t.leftAt(env.clock.now), const Duration(seconds: 56));
  });

  test('pause, resume and more time', () async {
    final t = await timers.start(length: m * 10);
    env.clock.advance(m * 4);
    await timers.pause(t.id);
    expect(await timers.pause(t.id), isNull);
    env.clock.advance(m * 30);
    expect((await timers.addTime(t.id, m))!.leftAt(env.clock.now), m * 7);
    final going = (await timers.resume(t.id))!;
    expect(going.endsAtUtc, env.clock.now.add(m * 7));
    expect(going.total, m * 11);
    env.clock.advance(m * 8);
    final again = (await timers.addTime(t.id, m))!;
    expect(again.leftAt(env.clock.now), m);
    expect(again.total, m);
  });

  test('cancel ends it for good', () async {
    final t = await timers.start(length: m);
    expect(
      (await timers.cancel(t.id))!.phaseAt(env.clock.now),
      TimerPhase.cancelled,
    );
    expect(await timers.cancel(t.id), isNull);
    expect(await timers.addTime(t.id, m), isNull);
    expect(await timers.resume(t.id), isNull);
  });

  test('limits, and old timers go when a new one starts', () async {
    await expectLater(
      timers.start(length: Duration.zero),
      throwsA(isA<TimerLimit>()),
    );
    await expectLater(
      timers.start(length: timerMax + m),
      throwsA(isA<TimerLimit>()),
    );
    for (var i = 0; i < timerMaxActive; i++) {
      await timers.start(length: m);
    }
    await expectLater(timers.start(length: m), throwsA(isA<TimerLimit>()));
    env.clock.advance(const Duration(days: 2));
    await timers.start(length: m);
    expect(await timers.all(), hasLength(1));
  });

  test('stays out of History, and Undo takes the start back', () async {
    final done = await env.history.runUndoable(
      () => timers.start(length: m, name: 'Tea'),
    );
    expect(await env.history.watchHistory().first, isEmpty);
    expect(await env.history.undoAction(done), isA<UndoApplied>());
    expect(await timers.all(), isEmpty);
  });

  test('an unreadable value counts as no timers', () async {
    await env.settings.setString(SettingKeys.countdownTimers, '{oops');
    expect(await timers.all(), isEmpty);
  });
}
