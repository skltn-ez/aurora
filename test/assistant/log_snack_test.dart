import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/food_estimates.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The words from the user's screenshot of 2026-12-29.
const String lays =
    'LOG a Lays chips too idk the amount but it was 50 Rs in Nepal';

Map<String, Object?> foodItem(
  String name, {
  num quantity = 1,
  num kcal = 0,
  num protein = 0,
  num carbs = 0,
  num fat = 0,
  bool? estimated,
}) => <String, Object?>{
  'name': name,
  'quantity': quantity,
  'kcal': kcal,
  'protein': protein,
  'carbs': carbs,
  'fat': fat,
  'estimated': ?estimated,
};

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<List<CardEntry>> cards(Rig rig) async =>
      (await rig.chat()).whereType<CardEntry>().toList();

  Future<Rig> answering(List<Map<String, Object?>> actions) async {
    final FakeAi ai = FakeAi()..script.add(claudeText(understandText(actions)));
    final Rig rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    return rig;
  }

  test('a snack with a price is logged the first time without an AI', () async {
    final Rig rig = Rig(env);
    await rig.engine.send(lays);

    final List<CardEntry> shown = await cards(rig);
    expect(shown.map((c) => c.title), <String>['Lays chips', 'Lays chips']);
    expect(
      shown.first.detail,
      'About 280 kcal, 3 g protein, breakfast, estimate',
    );
    expect(shown.last.detail, 'Rs 50, Eating out');
    expect(textsOf(await rig.chat()).join(), isNot(contains('no habit')));
  });

  test('the same when the AI service fails', () async {
    final FakeAi ai = FakeAi()..script.add('offline');
    final Rig rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
    await rig.engine.send(lays);
    expect(await cards(rig), hasLength(2));
  });

  test('an unknown amount of 0 does not cost the AI answer', () async {
    final Rig rig = await answering(<Map<String, Object?>>[
      aiAction(
        action: 'add_meal',
        mealType: 'snack',
        items: <Object?>[
          foodItem(
            'Lays chips',
            quantity: 0,
            kcal: 160,
            protein: 2,
            estimated: true,
          ),
        ],
      ),
      aiAction(action: 'add_spending', amount: 50, category: 'Eating out'),
    ]);
    await rig.engine.send(lays);

    final List<CardEntry> shown = await cards(rig);
    expect(shown.first.detail, 'About 160 kcal, 2 g protein, snack, estimate');
    expect(shown.last.title, 'Lays chips');
  });

  test('0 kcal from the AI is estimated, never saved as 0', () async {
    final Rig rig = await answering(<Map<String, Object?>>[
      aiAction(
        action: 'add_meal',
        mealType: 'snack',
        items: <Object?>[foodItem('Lays chips')],
      ),
      aiAction(action: 'add_spending', amount: 50, category: 'Eating out'),
    ]);
    await rig.engine.send(
      'Yeah as snack but Im not sure about the nutrition value',
    );

    final List<CardEntry> shown = await cards(rig);
    expect(shown.first.detail, 'About 280 kcal, 3 g protein, snack, estimate');
    expect(shown.last.title, 'Lays chips');
    final saved = await env.db.select(env.db.mealItems).get();
    expect(saved.single.kcal, 280);
  });

  test('a food nobody can estimate is asked about, not saved as 0', () async {
    final Rig rig = await answering(<Map<String, Object?>>[
      aiAction(
        action: 'add_meal',
        mealType: 'snack',
        items: <Object?>[foodItem('Zorbleflakes')],
      ),
    ]);
    await rig.engine.send('log a zorbleflakes');
    expect(await env.db.select(env.db.mealItems).get(), isEmpty);
    expect(textsOf(await rig.chat()).join(), contains("I don't know that one"));
  });

  group('repairFood', () {
    MealItem repaired(MealItem item, [String text = 'log it']) => (repairFood(
      AddMeal(items: <MealItem>[item], mealType: MealType.snack),
      text,
    ) as AddMeal).items.single;

    test('leaves drinks without calories at 0', () {
      for (final String name in <String>['Water', 'Diet coke', 'Black tea']) {
        final MealItem item = repaired(MealItem(name: name, kcal: 0));
        expect(item.kcal, 0, reason: name);
        expect(item.estimated, isFalse, reason: name);
      }
      expect(repaired(const MealItem(name: 'Milk tea', kcal: 0)).kcal, 90);
    });

    test('keeps the zero the user said', () {
      const MealItem jelly = MealItem(name: 'Jelly', kcal: 0);
      expect(repaired(jelly, 'log jelly, 0 calories').kcal, 0);
    });

    test('works out calories from the macros', () {
      const MealItem bar = MealItem(
        name: 'Bar',
        kcal: 0,
        protein: 10,
        carbs: 20,
        fat: 5,
      );
      expect(repaired(bar).kcal, 165);
      expect(repaired(bar).estimated, isTrue);
    });

    test('numbers the user said are never called an estimate', () {
      const MealItem said = MealItem(name: 'Bar', kcal: 165, estimated: true);
      expect(repaired(said, 'bar 165 kcal, not sure which').estimated, isFalse);
      const MealItem guessed = MealItem(name: 'Bar', kcal: 165);
      expect(repaired(guessed).estimated, isFalse);
      expect(repaired(guessed, 'bar, idk how much').estimated, isTrue);
    });
  });

  group('the built-in parser', () {
    LocalAgentResult p(String text, [List<String> habits = const <String>[]]) =>
        LocalAgent.parse(
          text,
          DateTime.utc(2025, 12, 22, 9),
          LocalAgentContext(habitNames: habits),
        );

    test('reads a known food after log', () {
      final LocalAgentResult r = p('log two bananas and a coffee');
      expect((r as AddMeal).items.map((i) => i.kcal), <double>[210, 5]);
    });

    test('a habit with that name still wins', () {
      expect(p('log coffee', <String>['Coffee']), isA<LogHabit>());
    });

    test('things that are not food stay habits', () {
      for (final String text in <String>[
        'log my run',
        'log 8 glasses of water',
        'log 5000 steps',
      ]) {
        expect(p(text), isA<LogHabit>(), reason: text);
      }
    });

    test('an unknown thing with a price is asked about', () {
      final LocalAgentResult r = p('log a Kurkure it was 20 Rs');
      expect((r as NotUnderstood).asks, isTrue);
    });
  });
}
