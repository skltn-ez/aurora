import 'dart:convert';
import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;
  setUp(() => env = Env());
  tearDown(() => env.close());

  test('undoing an accept does not leave two pending proposals', () async {
    final p1 = await env.memory.propose(
      text: 'Gym on Mondays',
      topic: MemoryTopics.routine,
    ) as MemoryProposalReady;
    await env.memory.accept(p1.proposal.id);
    // A second pattern is noticed and waiting while the accept is undone.
    final p2 = await env.memory.propose(
      text: 'Early nights please',
      topic: MemoryTopics.talk,
    ) as MemoryProposalReady;

    expect(await env.history.undoLatest(), isA<UndoApplied>());
    expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);

    final proposals = await env.db.select(env.db.memoryProposals).get();
    final pending = proposals
        .where((p) => p.state == MemoryProposalStates.pending)
        .toList();
    expect(pending, hasLength(1));
    expect(pending.single.id, p2.proposal.id);

    // The undone proposal is neither pending nor declined: its key stays
    // re-proposable once the waiting slot frees up.
    final undone = proposals.firstWhere((p) => p.id == p1.proposal.id);
    expect(undone.state, isNot(MemoryProposalStates.pending));
    expect(undone.state, isNot(MemoryProposalStates.declined));
    await env.memory.decline(p2.proposal.id);
    expect(
      await env.memory.propose(
        text: 'gym on Mondays!',
        topic: MemoryTopics.routine,
      ),
      isA<MemoryProposalReady>(),
    );
  });

  test('clearAll wipes fact text from the database and wal files', () async {
    final dir = await Directory.systemTemp.createTemp('aurora_memory_');
    final dbFile = File('${dir.path}/aurora.db');
    final walFile = File('${dbFile.path}-wal');
    final db = AuroraDatabase(NativeDatabase(dbFile));
    var closed = false;
    Future<void> shutdown() async {
      if (closed) return;
      closed = true;
      await db.close();
    }

    addTearDown(() async {
      await shutdown();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    const secret = 'zxqwvulcan velvet fact text';
    try {
      await db.customStatement('PRAGMA journal_mode=WAL');
      final mode = await db.customSelect('PRAGMA journal_mode').getSingle();
      expect(mode.data.values.first, 'wal');

      final memory = MemoryRepository(
        db,
        AppClock(clock: () => DateTime.utc(2025, 1, 1)),
      );
      await memory.add(text: secret, topic: MemoryTopics.talk);
      await memory.clearAll();

      // The TRUNCATE checkpoint leaves the WAL empty while the connection
      // is still open.
      if (await walFile.exists()) {
        expect(await walFile.length(), 0);
      }

      await shutdown();
      for (final f in [dbFile, walFile]) {
        if (!await f.exists()) continue;
        final content = utf8.decode(
          await f.readAsBytes(),
          allowMalformed: true,
        );
        expect(content, isNot(contains(secret)), reason: f.path);
      }
    } finally {
      await shutdown();
    }
  });
}
