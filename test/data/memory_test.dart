import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });

  tearDown(() => env.close());

  group('settings and validation', () {
    test('useMemory and noticePatterns default to true', () async {
      expect(await env.settings.getBool(SettingKeys.useMemory), isTrue);
      expect(await env.settings.getBool(SettingKeys.noticePatterns), isTrue);
    });

    test('empty, overlong and unknown-topic text are invalid', () async {
      expect(
        await env.memory.add(text: '   ', topic: MemoryTopics.talk),
        isA<MemoryInvalid>(),
      );
      expect(
        await env.memory.add(
          text: 'x' * (MemoryRepository.maxTextLength + 1),
          topic: MemoryTopics.talk,
        ),
        isA<MemoryInvalid>(),
      );
      expect(
        await env.memory.add(text: 'ok', topic: 'bogus'),
        isA<MemoryInvalid>(),
      );
      expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
    });

    test('exactly 140 characters is allowed', () async {
      final r = await env.memory.add(
        text: 'y' * MemoryRepository.maxTextLength,
        topic: MemoryTopics.talk,
      );
      expect(r, isA<MemorySaved>());
    });
  });

  group('add', () {
    test('remembers with the design wording and undoes', () async {
      final r = await env.memory.add(
        text: "I'm vegetarian",
        topic: MemoryTopics.food,
        sourceDetail: 'You told me today',
      );
      expect(r, isA<MemorySaved>());
      final fact = (r as MemorySaved).fact;
      expect(fact.content, "I'm vegetarian");
      expect(fact.topic, MemoryTopics.food);
      expect(fact.source, MemorySources.user);
      expect(fact.sourceDetail, 'You told me today');
      expect(fact.lastUsedAtUtc, isNull);

      final facts = await env.memory.watchFacts().first;
      expect(facts.single.id, fact.id);
      final byTopic = await env.memory.watchByTopic(MemoryTopics.food).first;
      expect(byTopic.single.id, fact.id);
      expect(await env.memory.watchByTopic(MemoryTopics.money).first, isEmpty);

      final history = await env.history.watchHistory(kind: 'memory').first;
      expect(history.single.summary, "Remembered: I'm vegetarian");
      expect(history.single.who, 'user');

      expect(await env.history.undoLatest(), isA<UndoApplied>());
      expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
    });

    test('a duplicate updates the existing fact', () async {
      final first = await env.memory.add(
        text: 'I keep Sunday mornings free',
        topic: MemoryTopics.routine,
      );
      final id = (first as MemorySaved).fact.id;
      env.clock.advance(const Duration(minutes: 5));

      final second = await env.memory.add(
        text: '  i KEEP   sunday mornings free!!!  ',
        topic: MemoryTopics.routine,
      );
      expect(second, isA<MemorySaved>());
      expect((second as MemorySaved).updated, isTrue);
      expect(second.fact.id, id);

      final facts = await env.db.select(env.db.memoryFacts).get();
      expect(facts, hasLength(1));
      expect(facts.single.content, 'i KEEP   sunday mornings free!!!');
      // Merged, not recreated: creation time kept, update time moved on.
      expect(facts.single.createdAtUtc, first.fact.createdAtUtc);
      expect(facts.single.updatedAtUtc, isNot(facts.single.createdAtUtc));

      final history = await env.history.watchHistory(kind: 'memory').first;
      expect(
        history.first.summary,
        'Memory changed to: i KEEP   sunday '
        'mornings free!!!',
      );
    });

    test('watchFacts groups in design order', () async {
      await env.memory.add(text: 'talk fact', topic: MemoryTopics.talk);
      await env.memory.add(text: 'food fact', topic: MemoryTopics.food);
      await env.memory.add(text: 'routine fact', topic: MemoryTopics.routine);
      await env.memory.add(text: 'money fact', topic: MemoryTopics.money);
      final facts = await env.memory.watchFacts().first;
      expect(facts.map((f) => f.topic), [
        MemoryTopics.routine,
        MemoryTopics.food,
        MemoryTopics.money,
        MemoryTopics.talk,
      ]);
    });
  });

  group('secrets', () {
    test('keys, passwords, PINs and card numbers are refused', () async {
      final secrets = [
        'my api key is sk-abc123def456ghi789',
        'password: hunter2',
        'my pin is 4521',
        'card 4111 1111 1111 1111',
        'token xK9mQ2vL8nP4rT6yU1wE3rT5yU1wE3',
      ];
      for (final text in secrets) {
        final r = await env.memory.add(text: text, topic: MemoryTopics.talk);
        expect(r, isA<MemorySecret>(), reason: text);
        expect(r.toString(), isNot(contains(text)), reason: text);
      }
      expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
      // Refusals are not changes: nothing reaches the change log either.
      expect(await env.db.select(env.db.changeLogs).get(), isEmpty);
    });

    test('ordinary facts and non-Luhn numbers are fine', () async {
      for (final text in [
        'I was born on 1990-05-14',
        'my password manager is fine',
        'order 1234567890123 arrived',
      ]) {
        final r = await env.memory.add(text: text, topic: MemoryTopics.talk);
        expect(r, isA<MemorySaved>(), reason: text);
        await env.memory.delete((r as MemorySaved).fact.id);
      }
    });
  });

  group('memory off', () {
    test(
      'no saves and no use, but view, edit, delete and clear work',
      () async {
        final r = await env.memory.add(
          text: 'I drink coffee',
          topic: MemoryTopics.food,
        );
        final fact = (r as MemorySaved).fact;
        await env.settings.setBool(SettingKeys.useMemory, false);

        expect(
          await env.memory.add(text: 'new fact', topic: MemoryTopics.talk),
          isA<MemoryOff>(),
        );
        expect(
          await env.memory.propose(text: 'noticed', topic: MemoryTopics.talk),
          isA<MemoryOff>(),
        );
        expect(await env.memory.factsForRequest(words: 'coffee'), isEmpty);

        // Still visible, editable and deletable.
        final facts = await env.memory.watchFacts().first;
        expect(facts.single.id, fact.id);
        expect(
          await env.memory.edit(fact.id, text: 'I drink tea'),
          isA<MemorySaved>(),
        );
        expect(await env.memory.delete(fact.id), isTrue);
        expect(await env.memory.clearAll(), isA<MemoryUndoHandle>());
      },
    );
  });

  group('proposals', () {
    test('noticePatterns off refuses propose but not add', () async {
      await env.settings.setBool(SettingKeys.noticePatterns, false);
      expect(
        await env.memory.propose(
          text: 'You skip the gym after 5 pm',
          topic: MemoryTopics.routine,
        ),
        isA<MemoryNoticingOff>(),
      );
      expect(
        await env.memory.add(text: 'I run', topic: MemoryTopics.routine),
        isA<MemorySaved>(),
      );
    });

    test('one pending at a time; decline blocks re-asking', () async {
      final p = await env.memory.propose(
        text: 'You skip the gym after 5 pm',
        topic: MemoryTopics.routine,
        sourceDetail: 'I noticed a pattern',
      );
      expect(p, isA<MemoryProposalReady>());
      final prop = (p as MemoryProposalReady).proposal;
      expect(prop.state, MemoryProposalStates.pending);
      expect(prop.key, normalizeMemoryText(prop.content));

      final pending = await env.memory.watchPendingProposal().first;
      expect(pending?.id, prop.id);

      // Second proposal while one is pending: refused.
      expect(
        await env.memory.propose(text: 'Other', topic: MemoryTopics.talk),
        isA<MemoryProposalPending>(),
      );

      // Decline: state recorded, slot frees, same pattern never returns.
      final declined = await env.memory.decline(prop.id);
      expect(declined?.state, MemoryProposalStates.declined);
      expect(declined?.decidedAtUtc, isNotNull);
      expect(await env.memory.watchPendingProposal().first, isNull);
      expect(
        await env.memory.propose(
          text: 'you SKIP the gym after 5 pm!',
          topic: MemoryTopics.routine,
        ),
        isA<MemoryDeclinedBefore>(),
      );
      // A different pattern can be proposed now.
      expect(
        await env.memory.propose(text: 'You get paid early', topic: 'money'),
        isA<MemoryProposalReady>(),
      );
    });

    test('proposing a known fact returns it unchanged', () async {
      final r = await env.memory.add(
        text: 'I am vegetarian',
        topic: MemoryTopics.food,
      );
      final fact = (r as MemorySaved).fact;
      final p = await env.memory.propose(
        text: 'i am   vegetarian.',
        topic: MemoryTopics.food,
      );
      expect(p, isA<MemoryAlreadyKnown>());
      expect((p as MemoryAlreadyKnown).fact.id, fact.id);
      expect(await env.db.select(env.db.memoryProposals).get(), isEmpty);
    });

    test(
      'accept saves a noticed fact and undo restores the pending state',
      () async {
        final p = await env.memory.propose(
          text: 'You get paid on the 1st',
          topic: MemoryTopics.money,
        );
        final prop = (p as MemoryProposalReady).proposal;
        final r = await env.memory.accept(prop.id);
        expect(r, isA<MemorySaved>());
        final fact = (r as MemorySaved).fact;
        expect(fact.source, MemorySources.noticed);
        expect(fact.content, 'You get paid on the 1st');

        final proposals = await env.db.select(env.db.memoryProposals).get();
        expect(proposals.single.state, MemoryProposalStates.accepted);
        final history = await env.history.watchHistory(kind: 'memory').first;
        expect(history.single.summary, 'Remembered: You get paid on the 1st');

        expect(await env.history.undoLatest(), isA<UndoApplied>());
        expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
        expect(
          (await env.db.select(env.db.memoryProposals).get()).single.state,
          MemoryProposalStates.pending,
        );
      },
    );

    test('accept of a missing or decided proposal is invalid', () async {
      expect(await env.memory.accept('nope'), isA<MemoryInvalid>());
      final p = await env.memory.propose(text: 'Maybe', topic: 'talk');
      final prop = (p as MemoryProposalReady).proposal;
      await env.memory.decline(prop.id);
      expect(await env.memory.accept(prop.id), isA<MemoryInvalid>());
    });
  });

  group('edit and delete', () {
    test('edit logs "Memory changed to" and undo restores', () async {
      final r = await env.memory.add(text: 'I like tea', topic: 'food');
      final id = (r as MemorySaved).fact.id;

      expect(await env.memory.edit(id, topic: 'bogus'), isA<MemoryInvalid>());
      expect(
        await env.memory.edit(id, text: 'password: hunter2'),
        isA<MemorySecret>(),
      );
      expect(
        (await env.db.select(env.db.memoryFacts).get()).single.content,
        'I like tea',
      );

      final e = await env.memory.edit(
        id,
        text: 'I like green tea',
        topic: MemoryTopics.talk,
      );
      expect(e, isA<MemorySaved>());
      final fact = (await env.db.select(env.db.memoryFacts).get()).single;
      expect(fact.content, 'I like green tea');
      expect(fact.topic, MemoryTopics.talk);

      final history = await env.history.watchHistory(kind: 'memory').first;
      expect(history.first.summary, 'Memory changed to: I like green tea');
      await env.history.undoLatest();
      final back = (await env.db.select(env.db.memoryFacts).get()).single;
      expect(back.content, 'I like tea');
      expect(back.topic, MemoryTopics.food);
    });

    test(
      'delete logs "Forgot" and undo restores; missing id is false',
      () async {
        final r = await env.memory.add(
          text: 'Temporary fact',
          topic: MemoryTopics.talk,
        );
        final id = (r as MemorySaved).fact.id;
        expect(await env.memory.delete(id), isTrue);
        expect(await env.memory.delete(id), isFalse);
        expect(await env.memory.delete('nope'), isFalse);

        final history = await env.history.watchHistory(kind: 'memory').first;
        expect(history.first.summary, 'Forgot: Temporary fact');
        await env.history.undoLatest();
        expect(
          (await env.db.select(env.db.memoryFacts).get()).single.content,
          'Temporary fact',
        );
      },
    );
  });

  group('factsForRequest and closestMatch', () {
    test('ranks by words then recency, honours topics and limit', () async {
      await env.memory.add(text: 'I am vegetarian', topic: MemoryTopics.food);
      await env.memory.add(
        text: 'I drink coffee every morning',
        topic: MemoryTopics.food,
      );
      await env.memory.add(
        text: 'I get paid on the 1st',
        topic: MemoryTopics.money,
      );

      // Topic filter plus keyword: the vegetarian fact wins.
      var r = await env.memory.factsForRequest(
        topics: const [MemoryTopics.food],
        words: 'vegetarian lunch',
      );
      expect(r.first.content, 'I am vegetarian');
      expect(r.map((f) => f.topic), everyElement(MemoryTopics.food));

      // limit cuts the list.
      r = await env.memory.factsForRequest(limit: 1);
      expect(r, hasLength(1));

      // Equal scores: most recently used wins.
      final alpha1 = await env.memory.add(
        text: 'alpha fact one',
        topic: MemoryTopics.routine,
      );
      env.clock.advance(const Duration(minutes: 1));
      await env.memory.add(text: 'alpha fact two', topic: MemoryTopics.routine);
      r = await env.memory.factsForRequest(words: 'alpha', limit: 1);
      expect(r.single.content, 'alpha fact two');
      env.clock.advance(const Duration(minutes: 1));
      await env.memory.markUsed((alpha1 as MemorySaved).fact.id);
      r = await env.memory.factsForRequest(words: 'alpha', limit: 1);
      expect(r.single.content, 'alpha fact one');
      expect(r.single.lastUsedAtUtc, isNotNull);
      // markUsed is not a logged change.
      final logs = await env.db.select(env.db.changeLogs).get();
      expect(logs.where((l) => l.summary.contains('alpha')), hasLength(2));
    });

    test('closestMatch finds the forget target or none', () async {
      await env.memory.add(
        text: "You're allergic to peanuts",
        topic: MemoryTopics.food,
      );
      final m = await env.memory.closestMatch(
        'forget that I am allergic to peanuts',
      );
      expect(m?.content, "You're allergic to peanuts");
      expect(
        await env.memory.closestMatch('forget that my dog is named rex'),
        isNull,
      );
    });
  });

  group('clearAll', () {
    test(
      'wipes facts, proposals and memory history; handle restores',
      () async {
        await env.memory.add(text: 'Secret fact alpha', topic: 'routine');
        await env.memory.add(text: 'Secret fact beta', topic: 'food');
        // Leave an undo row behind too: its snapshots hold fact text.
        await env.history.undoLatest();
        await env.memory.propose(text: 'noticed gamma', topic: 'talk');
        // A non-memory change survives the scrub.
        await env.tasks.createTask(title: 'Keep me', day: '2025-12-22');

        final handle = await env.memory.clearAll();
        // Beta was undone before the clear, so only alpha is a live fact.
        expect(handle.facts, hasLength(1));
        expect(handle.proposals, hasLength(1));
        expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
        expect(await env.db.select(env.db.memoryProposals).get(), isEmpty);

        // No fact text anywhere in the change log, undo data included; only
        // the memory rows are gone.
        final logs = await env.db.select(env.db.changeLogs).get();
        expect(logs, hasLength(1));
        expect(logs.single.summary, 'Added Keep me');
        for (final l in logs) {
          for (final blob in [l.summary, l.beforeState, l.afterState]) {
            expect(blob ?? '', isNot(contains('Secret fact')), reason: '$l');
            expect(blob ?? '', isNot(contains('noticed gamma')), reason: '$l');
          }
        }

        // In-memory undo restores the rows; a second restore is a no-op.
        await handle.restore();
        final facts = await env.db.select(env.db.memoryFacts).get();
        expect(facts.map((f) => f.content), ['Secret fact alpha']);
        expect(await env.db.select(env.db.memoryProposals).get(), hasLength(1));
        await handle.restore();
        expect(await env.db.select(env.db.memoryFacts).get(), hasLength(1));
      },
    );
  });

  group('export and delete everything', () {
    test(
      'export includes memory tables; deleteEverything clears them',
      () async {
        await env.memory.add(text: 'Memory export fact', topic: 'talk');
        await env.memory.propose(text: 'noticed proposal', topic: 'money');

        final json = jsonDecode(await env.export.exportJson()) as Map;
        final data = json['data'] as Map;
        expect((data['memoryFacts'] as List), hasLength(1));
        expect((data['memoryProposals'] as List), hasLength(1));
        expect(
          ((data['memoryFacts'] as List).single as Map)['content'],
          'Memory export fact',
        );

        await env.db.deleteEverything();
        expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
        expect(await env.db.select(env.db.memoryProposals).get(), isEmpty);
        final counts = await tableCounts(env.db);
        expect(counts['memoryFacts'], 0);
        expect(counts['memoryProposals'], 0);
      },
    );
  });
}
