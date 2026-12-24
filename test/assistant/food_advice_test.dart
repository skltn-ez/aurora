import 'package:aurora/assistant/assistant.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 24, 9)));
  tearDown(() => env.close());

  test('food advice goes to AI and shows its words', () async {
    const answer = 'Try a lentil soup or a small chicken salad.';
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([aiAction(action: 'question')], answer: answer),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('What should I have for lunch?');

    expect(ai.requests, hasLength(1));
    expect(textsOf(await rig.chat()), contains(answer));
  });

  test('food advice falls back to calorie answer when AI is offline', () async {
    final ai = FakeAi()..script.add('offline');
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    await rig.engine.send('What should I have for lunch?');

    expect(
      textsOf(await rig.chat()),
      contains(
        'Nothing logged yet today, so 2100 kcal is left. '
        '120 g protein is left.',
      ),
    );
  });

  test('food advice uses the built-in answer when no key is saved', () async {
    final rig = Rig(env);

    await rig.engine.send('What should I have for lunch?');

    expect(
      textsOf(await rig.chat()),
      contains(
        'Nothing logged yet today, so 2100 kcal is left. '
        '120 g protein is left.',
      ),
    );
  });

  test('specified meal protein is saved and shown on its card', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'add_meal',
              mealType: 'breakfast',
              items: [
                {
                  'name': 'black tea',
                  'quantity': 1,
                  'kcal': 0,
                  'protein': 0,
                  'carbs': 0,
                  'fat': 0,
                },
                {
                  'name': 'biscuit',
                  'quantity': 1,
                  'kcal': 50,
                  'protein': 7,
                  'carbs': 8,
                  'fat': 2,
                },
              ],
            ),
          ]),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send(
      'Black tea and 50 cal biscuit with 7 g protein for breakfast',
    );

    final items = await env.db.select(env.db.mealItems).get();
    expect(items.map((item) => item.proteinG), [0, 7]);
    expect(
      lastCard(await rig.chat()).detail,
      '50 kcal, 7 g protein, breakfast',
    );
  });

  test(
    'whole-message title marks are omitted and partial marks remain',
    () async {
      final rig = Rig(env);
      await rig.engine.send('milk!');
      final whole = (await rig.chat()).whereType<UserEntry>().last;
      expect(whole.marks.where((mark) => mark.kind == MarkKind.title), isEmpty);

      await rig.engine.send('add a task called Call Sam tomorrow');
      final partial = (await rig.chat()).whereType<UserEntry>().last;
      expect(
        partial.marks.where((mark) => mark.kind == MarkKind.title).single,
        isA<TextMark>(),
      );
    },
  );
}
