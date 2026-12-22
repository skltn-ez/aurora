import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;
  setUp(() => env = Env());
  tearDown(() => env.close());

  Future<MemoryFact> fact(String text, String topic) async =>
      (await env.memory.add(text: text, topic: topic) as MemorySaved).fact;

  test('unrelated facts are not handed to the AI service', () async {
    await fact('Rent is due on the 5th', MemoryTopics.money);
    await fact('I am allergic to peanuts', MemoryTopics.food);
    final got = await env.memory.factsForRequest(words: 'any peanuts in this');
    expect(got.map((f) => f.content), ['I am allergic to peanuts']);
  });

  test('small talk sends no facts', () async {
    await fact('I am allergic to peanuts', MemoryTopics.food);
    expect(await env.memory.factsForRequest(words: 'and then'), isEmpty);
  });

  test('a noticed fact cannot be accepted while memory is off', () async {
    final p = await env.memory.propose(
      text: 'Gym on Mondays',
      topic: 'routine',
    ) as MemoryProposalReady;
    await env.settings.setBool(SettingKeys.useMemory, false);
    expect(await env.memory.accept(p.proposal.id), isA<MemoryOff>());
    expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
  });

  test('Undo still works after a fact was used', () async {
    final f = await fact('I like short answers', MemoryTopics.talk);
    await env.memory.markUsed(f.id);
    expect(await env.history.undoLatest(), isA<UndoApplied>());
    expect(await env.db.select(env.db.memoryFacts).get(), isEmpty);
  });

  test('forget does not pick a fact that shares one common word', () async {
    await fact('I have dinner with mum on Sundays', MemoryTopics.routine);
    expect(await env.memory.closestMatch('that I have a red car'), isNull);
    expect(
      (await env.memory.closestMatch('dinner with mum'))?.content,
      'I have dinner with mum on Sundays',
    );
  });

  test('cleared text is wiped from the database file', () async {
    final row = await env.db.customSelect('PRAGMA secure_delete').getSingle();
    expect(row.data.values.first, 1);
  });
}
