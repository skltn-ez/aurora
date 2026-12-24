import 'package:aurora/online/browser/memory_browser_vault.dart';
import 'package:aurora/online/core/api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pulled rows keep the highest seq per k and move the cursor', () async {
    final MemoryBrowserVault vault = MemoryBrowserVault();
    await vault.savePulled(3, <OnlinePullRow>[
      const OnlinePullRow(k: 'a', stamp: 1, seq: 4, body: 'old'),
      const OnlinePullRow(k: 'b', stamp: 2, seq: 5, body: 'bee'),
    ], 5);
    await vault.savePulled(3, <OnlinePullRow>[
      const OnlinePullRow(k: 'a', stamp: 3, seq: 8, body: 'new'),
      const OnlinePullRow(k: 'a', stamp: 2, seq: 6, body: 'stale'),
    ], 8);

    final rows = (await vault.readSnapshot()).rows;
    final byK = <String, OnlinePullRow>{for (final r in rows) r.k: r};
    expect(byK['a']!.seq, 8);
    expect(byK['a']!.body, 'new');
    expect(byK['b']!.body, 'bee');
    expect((await vault.readSnapshot()).cursor, 8);
  });

  test('a new epoch forgets rows, waiting and the kept key', () async {
    final MemoryBrowserVault vault = MemoryBrowserVault();
    await vault.saveCopyMeta(
      epoch: 1,
      kdfJson: <String, Object?>{'v': 1},
      wrapped: 'wrapped',
    );
    await vault.savePulled(1, <OnlinePullRow>[
      const OnlinePullRow(k: 'a', stamp: 1, seq: 1, body: 'old'),
    ], 1);
    await vault.saveWaiting(1, <OnlinePushedRow>[
      const OnlinePushedRow(k: 'a', stamp: 2, body: 'waiting'),
    ]);
    await vault.saveStayKey(List<int>.filled(32, 7));

    await vault.savePulled(2, <OnlinePullRow>[
      const OnlinePullRow(k: 'c', stamp: 1, seq: 1, body: 'new'),
    ], 1);
    final snapshot = await vault.readSnapshot();
    expect(snapshot.epoch, 2);
    expect(snapshot.rows.map((r) => r.k), <String>['c']);
    expect(snapshot.waiting, isEmpty);
    expect(snapshot.hasStayKey, isFalse);
  });

  test('forget copy keeps the sign in, clear all removes it', () async {
    final MemoryBrowserVault vault = MemoryBrowserVault();
    await vault.save(
      OnlineTokens(
        accessToken: 'access',
        refreshToken: 'refresh',
        expiresAt: DateTime.utc(2026, 12, 24),
        userId: 'user',
      ),
    );
    await vault.saveCopyMeta(
      epoch: 1,
      kdfJson: <String, Object?>{},
      wrapped: 'w',
    );
    await vault.forgetCopy();
    expect((await vault.readSnapshot()).tokens, isNotNull);
    expect((await vault.readSnapshot()).epoch, isNull);

    await vault.clearAll();
    expect(await vault.read(), isNull);
  });
}
