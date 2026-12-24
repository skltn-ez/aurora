// Measurements for the two sizes named in the review brief: a full sync of
// 2,000 rows and a restore of 20,000 rows. The numbers are printed so they
// can be reported.
import 'package:aurora/data/data.dart';
import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/core/crypto.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';
import 'sync_helpers.dart';

Future<void> _insertTasks(AuroraDatabase db, int count) async {
  await db.customStatement(
    'WITH RECURSIVE n(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM n '
    'WHERE x < $count) '
    'INSERT INTO tasks (id, title, day, reminder_lead_minutes, repeat, '
    'done, source, created_at_utc, updated_at_utc) '
    "SELECT 'bulk' || x, 'Task ' || x, '2026-12-24', 0, '', 0, 'user', "
    "'2026-12-24T00:00:00Z', '2026-12-24T00:00:00Z' FROM n",
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('timings for 2,000 row sync and 20,000 row restore', () async {
    final server = FakeServer(now: () => DateTime.utc(2026, 12, 24, 9));
    final a = TestDevice(
      server,
      name: 'Phone A',
      email: 'perf@example.com',
      password: 'correct horse',
      passphrase: 'a long passphrase',
    );
    await a.api.signUp(a.email, a.password, redirectTo: 'https://aurora.test');
    server.confirm(a.email);
    await a.signIn();
    await _insertTasks(a.db, 2000);

    final upload = Stopwatch()..start();
    await a.startCopy();
    upload.stop();

    final joinWatch = Stopwatch()..start();
    final b = await joinAccount(server, a, name: 'Phone B');
    joinWatch.stop();
    expect(await (b.db.select(b.db.tasks)..limit(1)).get(), hasLength(1));

    final rows = <OnlinePullRow>[];
    for (var i = 0; i < 20000; i++) {
      final pk = <Object?>['r$i'];
      final sealed = await sealRow(
        keys: a.keys!,
        userId: a.userId,
        epoch: a.epoch,
        table: 'tasks',
        primaryKey: pk,
        data: <String, Object?>{
          'id': 'r$i',
          'title': 'Restored $i',
          'day': '2026-12-24',
          'reminder_lead_minutes': 0,
          'repeat': '',
          'done': false,
          'source': 'user',
          'created_at_utc': '2026-12-24T00:00:00Z',
          'updated_at_utc': '2026-12-24T00:00:00Z',
        },
        stamp: 1000 + i,
      );
      rows.add(
        OnlinePullRow(
          k: sealed.k,
          stamp: sealed.stamp,
          seq: i + 1,
          body: sealed.body,
        ),
      );
    }

    final c = TestDevice(
      server,
      name: 'Browser C',
      email: a.email,
      password: a.password,
      passphrase: a.passphrase,
      browser: true,
    );
    c.userId = a.userId;
    c.epoch = a.epoch;
    c.keys = a.keys;
    c.attach();
    var progress = 0.0;
    final restore = Stopwatch()..start();
    await c.sync!.restore(
      rows: rows,
      cursor: 20000,
      waiting: const <OnlinePushedRow>[],
      onProgress: (value) => progress = value,
    );
    restore.stop();
    expect(progress, 1.0);
    final restored = await c.db
        .customSelect('SELECT count(*) AS n FROM tasks')
        .getSingle();
    expect(restored.read<int>('n'), 20000);

    // ignore: avoid_print
    print('PERF upload 2000 rows: ${upload.elapsedMilliseconds} ms');
    // ignore: avoid_print
    print('PERF pull 2000 rows: ${joinWatch.elapsedMilliseconds} ms');
    // ignore: avoid_print
    print('PERF restore 20000 rows: ${restore.elapsedMilliseconds} ms');

    await a.close();
    await b.close();
    await c.close();
  }, timeout: const Timeout(Duration(minutes: 4)));
}
