import 'package:aurora/agent/checkins/checkin_app_open.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('nothing recorded means unknown', () async {
    final env = envAt();
    addTearDown(env.close);
    expect(await readLastAppOpen(env.db, kNow), isNull);
  });

  test('recording writes a setting and no change-log row', () async {
    final env = envAt();
    addTearDown(env.close);
    await recordAppOpen(env.db, env.clock.ctx);
    final row = await (env.db.select(
      env.db.settings,
    )..where((s) => s.key.equals(lastAppOpenKey))).getSingle();
    expect(row.value, kNow.toIso8601String());
    expect(await env.db.select(env.db.changeLogs).get(), isEmpty);
  });

  test('a notification within one hour of use is held back', () async {
    final env = envAt();
    addTearDown(env.close);
    await recordAppOpen(env.db, env.clock.ctx);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    final r = await runAt(env, kNow.add(const Duration(minutes: 59)));
    expect(r.notification, isNull);
  });

  test('over one hour since use, the notification is allowed', () async {
    final env = envAt();
    addTearDown(env.close);
    await recordAppOpen(env.db, env.clock.ctx);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    final r = await runAt(env, kNow.add(const Duration(minutes: 61)));
    expect(r.notification, isNotNull);
  });

  test('a time in the future is treated as unknown', () async {
    final env = envAt();
    addTearDown(env.close);
    await env.db
        .into(env.db.settings)
        .insertOnConflictUpdate(
          Setting(
            key: lastAppOpenKey,
            type: 'string',
            value: kNow.add(const Duration(days: 2)).toIso8601String(),
          ),
        );
    expect(await readLastAppOpen(env.db, kNow), isNull);
    await env.money.addBill(
      title: 'Electricity',
      amountMinor: 450000,
      dueDay: '2025-12-25',
    );
    final r = await runAt(env, kNow);
    expect(r.notification, isNotNull);
  });
}
