import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

List<SuggestionCandidate> keyed(List<SuggestionCandidate> all, String prefix) =>
    [
      for (final c in all)
        if (c.key.startsWith(prefix)) c,
    ];

Future<void> spend(
  Env env,
  String day,
  int minor, {
  String cat = 'groceries',
}) => env.money.addTransaction(
  day: day,
  kind: 'expense',
  amountMinor: minor,
  categoryId: cat,
);

Future<void> meal(Env env, String day, int kcal, {String type = 'Dinner'}) =>
    env.food.createMeal(
      day: day,
      mealType: type,
      items: [MealItemDraft(name: 'Plate of $kcal', kcal: kcal)],
    );

void main() {
  group('bill without a reminder', () {
    test('a bill due in three days suggests a reminder', () async {
      final env = envAt();
      addTearDown(env.close);
      await env.money.addBill(
        title: 'Electricity',
        amountMinor: 450000,
        dueDay: '2025-12-25',
      );
      final found = keyed(await candidatesAt(env, kNow), 'bill:');
      expect(found, hasLength(1));
      expect(
        found.single.sentence,
        'Electricity is due in 3 days and has no reminder.',
      );
      expect(found.single.lockText, isNot(matches(RegExp(r'\d'))));
    });

    test('a bill due in four days is just over the window', () async {
      final env = envAt();
      addTearDown(env.close);
      await env.money.addBill(
        title: 'Electricity',
        amountMinor: 450000,
        dueDay: '2025-12-26',
      );
      expect(keyed(await candidatesAt(env, kNow), 'bill:'), isEmpty);
    });

    test('a bill with a linked task is not suggested', () async {
      final env = envAt();
      addTearDown(env.close);
      final t = await env.tasks.createTask(
        title: 'Pay water',
        day: '2025-12-24',
      );
      await env.money.addBill(
        title: 'Water',
        amountMinor: 90000,
        dueDay: '2025-12-24',
        taskId: t.id,
      );
      expect(keyed(await candidatesAt(env, kNow), 'bill:'), isEmpty);
    });

    test('an open Pay task with the same name counts as a reminder', () async {
      final env = envAt();
      addTearDown(env.close);
      await env.tasks.createTask(title: 'Pay Electricity', day: '2025-12-24');
      await env.money.addBill(
        title: 'Electricity',
        amountMinor: 450000,
        dueDay: '2025-12-25',
      );
      expect(keyed(await candidatesAt(env, kNow), 'bill:'), isEmpty);
    });
  });

  group('category near its limit', () {
    // Groceries is seeded with a limit of 12,000.00 (1,200,000 minor).
    test('at 85% with more than seven days left suggests a change', () async {
      final env = envAt();
      addTearDown(env.close);
      await spend(env, '2025-12-10', 1020000);
      final found = keyed(await candidatesAt(env, kNow), 'category:');
      expect(found, hasLength(1));
      expect(
        found.single.sentence,
        'Groceries is at 85% of its limit with 9 days left this month.',
      );
      final action = found.single.action as SetCategoryLimit;
      expect(action.from, 1200000);
      expect(action.to, 1380000);
    });

    test('at 84.99% is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await spend(env, '2025-12-10', 1019900);
      expect(keyed(await candidatesAt(env, kNow), 'category:'), isEmpty);
    });

    test('with seven days left is just under the window', () async {
      final env = envAt(atDay('2025-12-24', 9));
      addTearDown(env.close);
      await spend(env, '2025-12-10', 1100000);
      expect(
        keyed(await candidatesAt(env, atDay('2025-12-24', 9)), 'category:'),
        isEmpty,
      );
    });

    test('a new month starts from zero', () async {
      final env = envAt(atDay('2026-01-02', 9));
      addTearDown(env.close);
      await spend(env, '2025-12-10', 1100000);
      expect(
        keyed(await candidatesAt(env, atDay('2026-01-02', 9)), 'category:'),
        isEmpty,
      );
      await spend(env, '2026-01-01', 1020000);
      final found = keyed(
        await candidatesAt(env, atDay('2026-01-02', 9)),
        'category:',
      );
      expect(found, hasLength(1));
      expect(found.single.key, endsWith('2026-01'));
    });

    test('a switched-off money group is left out of the run', () async {
      final env = envAt();
      addTearDown(env.close);
      await spend(env, '2025-12-10', 1100000);
      await env.settings.setBool('suggestionsMoney', false);
      final result = await runAt(env, kNow);
      expect(result.created.where((s) => s.kind == 'money'), isEmpty);
    });
  });

  group('calories off the goal', () {
    test(
      'over on 3 of the last 5 logged days suggests a goal change',
      () async {
        final env = envAt();
        addTearDown(env.close);
        await meal(env, '2025-12-16', 2600);
        await meal(env, '2025-12-17', 2600);
        await meal(env, '2025-12-18', 2000);
        await meal(env, '2025-12-19', 2600);
        await meal(env, '2025-12-20', 2000);
        final found = keyed(await candidatesAt(env, kNow), 'calories:');
        expect(found, hasLength(1));
        expect(
          found.single.sentence,
          'Calories were over your goal on 3 of the last 5 logged days.',
        );
        expect((found.single.action as SetCalorieGoal).to, 2350);
      },
    );

    test('over on 2 of 5 days is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await meal(env, '2025-12-16', 2600);
      await meal(env, '2025-12-17', 2600);
      await meal(env, '2025-12-18', 2000);
      await meal(env, '2025-12-19', 2000);
      await meal(env, '2025-12-20', 2000);
      expect(keyed(await candidatesAt(env, kNow), 'calories:'), isEmpty);
    });

    test('under on 3 days suggests a goal change', () async {
      final env = envAt();
      addTearDown(env.close);
      await meal(env, '2025-12-18', 500);
      await meal(env, '2025-12-19', 500);
      await meal(env, '2025-12-20', 500);
      final found = keyed(await candidatesAt(env, kNow), 'calories:');
      expect(found.single.sentence, contains('under your goal'));
    });

    test('fewer than three logged days gives nothing', () async {
      final env = envAt();
      addTearDown(env.close);
      await meal(env, '2025-12-19', 2600);
      await meal(env, '2025-12-20', 2600);
      expect(keyed(await candidatesAt(env, kNow), 'calories:'), isEmpty);
    });

    test('a food sentence never gives health advice', () async {
      final env = envAt();
      addTearDown(env.close);
      await meal(env, '2025-12-18', 500);
      await meal(env, '2025-12-19', 500);
      await meal(env, '2025-12-20', 500);
      final found = keyed(await candidatesAt(env, kNow), 'calories:').single;
      expect(found.lockText, isEmpty);
      expect(found.sentence.toLowerCase(), isNot(contains('health')));
    });
  });
}
