import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<TextEntry> lastAnswer(Rig rig) async =>
      (await rig.chat()).whereType<TextEntry>().last;

  test('unknown food without a reader points at a key in Settings', () async {
    final Rig rig = Rig(env);

    await rig.engine.send('I had a bowl of stew');

    final TextEntry answer = await lastAnswer(rig);
    expect(answer.text, unknownFoodWithoutReader);
    expect(answer.action, TextAction.openCamera);
  });

  test('unknown food with a reader offers the camera', () async {
    final FakeAi ai = FakeAi();
    final Rig rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('I had a bowl of stew');

    final TextEntry answer = await lastAnswer(rig);
    expect(answer.text, endsWith(unknownFoodWithReader));
    expect(answer.action, TextAction.openCamera);
  });

  test('the planner follows the reader it is given', () async {
    final List<String> seen = <String>[];
    for (final bool reader in <bool>[true, false]) {
      final Planner planner = Planner(
        db: env.db,
        ctx: env.ctx,
        tasks: env.tasks,
        habits: env.habits,
        food: env.food,
        money: env.money,
        wishes: env.wishes,
        memory: env.memory,
        calendar: env.calendar,
        answers: Answers(
          db: env.db,
          ctx: env.ctx,
          tasks: env.tasks,
          food: env.food,
          money: env.money,
          calendar: env.calendar,
          settings: env.settings,
        ),
        currency: 'Rs',
        groups: env.groups,
        hasPhotoReader: () async => reader,
      );
      final parsed = LocalAgent.parse(
        'I had a bowl of stew',
        env.ctx.now(),
        const LocalAgentContext(
          defaultReminderTime: LocalTime(9, 0),
          defaultLeadMinutes: 10,
          currency: 'Rs',
        ),
      );
      final List<Step> steps = await planner.plan(parsed);
      final SayStep say = steps.whereType<SayStep>().single;
      expect(say.action, TextAction.openCamera);
      seen.add(say.text);
    }
    expect(seen, <String>[unknownFoodWithReader, unknownFoodWithoutReader]);
  });

  test('a refused key leads to the keys, not to the camera', () async {
    final env = Env();
    addTearDown(env.close);
    final ai = FakeAi()..script.add(http.Response('{}', 401));
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    await rig.engine.send('I had two zorbleflakes');
    final answer = (await rig.chat()).whereType<TextEntry>().last;
    expect(answer.text, startsWith('That key was not accepted.'));
    expect(answer.action, TextAction.openKeys);
  });
}
