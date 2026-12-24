import 'dart:async';
import 'dart:math' as math;

import 'package:aurora/data/aurora_database.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_client.dart';
import 'package:aurora/link/link_host.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('the phone database behind a DriftIsolate syncs both ways', () async {
    final DriftIsolate isolate = DriftIsolate.inCurrent(
      () => NativeDatabase.memory(),
    );
    final DatabaseConnection connection = await isolate.connect();
    final AuroraDatabase db = AuroraDatabase(connection);
    await db.customSelect('SELECT 1').get();
    addTearDown(() async {
      await db.close();
      await isolate.shutdownAll();
    });

    final FakeAgent agent = FakeAgent();
    DateTime now = DateTime(2026, 12, 24, 10);
    final LinkHost host = LinkHost(
      db: db,
      loadAsset: (String path) async => path == 'index.html'
          ? (bytes: <int>[60, 104, 116, 109, 108, 62], type: 'text/html')
          : null,
      version: '1.0.0',
      ai: agent,
      calendars: () async => const <LinkCalendar>[],
      idleOff: () async => false,
      clock: () => now,
      random: math.Random(3),
      addresses: () async => <String>['192.168.1.24'],
      allowLoopbackHost: true,
      tick: const Duration(milliseconds: 20),
    );
    await host.turnOn();
    final int port = host.boundPort;
    addTearDown(host.turnOff);

    final LinkClient client = LinkClient(
      base: Uri.parse('http://127.0.0.1:$port'),
      version: '1.0.0',
      memory: MemoryLinkMemory(),
      clock: () => now,
      retryDelays: const <Duration>[Duration(milliseconds: 30)],
    );
    addTearDown(client.disconnect);
    await client.connect(host.state.code!);
    await waitFor(() => client.state.stage == BrowserLinkStage.connected);

    final AuroraDatabase remote = AuroraDatabase(client.session!.database);

    // Browser to phone.
    final Completer<void> phoneSeen = Completer<void>();
    final StreamSubscription<List<Setting>> phoneSub = db
        .select(db.settings)
        .watch()
        .listen((List<Setting> rows) {
          if (rows.any(
            (Setting r) => r.key == 'from browser' && r.value == 'yes',
          )) {
            if (!phoneSeen.isCompleted) phoneSeen.complete();
          }
        });
    addTearDown(phoneSub.cancel);

    await remote
        .into(remote.settings)
        .insert(const Setting(key: 'from browser', type: 'text', value: 'yes'));
    await phoneSeen.future.timeout(const Duration(seconds: 5));

    // Phone to browser.
    final Completer<void> browserSeen = Completer<void>();
    final StreamSubscription<List<Setting>> browserSub = remote
        .select(remote.settings)
        .watch()
        .listen((List<Setting> rows) {
          if (rows.any(
            (Setting r) => r.key == 'from phone' && r.value == 'yes',
          )) {
            if (!browserSeen.isCompleted) browserSeen.complete();
          }
        });
    addTearDown(browserSub.cancel);

    await db
        .into(db.settings)
        .insert(const Setting(key: 'from phone', type: 'text', value: 'yes'));
    await browserSeen.future.timeout(const Duration(seconds: 5));

    // Stopping the link must never close the phone's database.
    await host.turnOff();
    final rows = await db.customSelect('SELECT 1 AS one').get();
    expect(rows.single.read<int>('one'), 1);
  });
}
