import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime clock = DateTime.utc(2025, 12, 22, 9);

LocalAgentResult p(String text) => LocalAgent.parse(text, clock);

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

void main() {
  group('AddMeal', () {
    test('"I had 2 eggs and toast"', () {
      final AddMeal meal = p('I had 2 eggs and toast') as AddMeal;
      expect(meal.mealType, MealType.breakfast);
      expect(meal.items, hasLength(2));
      expect(meal.items[0].name, 'egg');
      expect(meal.items[0].quantity, 2);
      expect(meal.items[0].kcal, 156);
      expect(meal.items[1].name, 'toast');
      expect(meal.totalKcal, 236);
    });

    test('"I ate dal bhat for lunch"', () {
      final AddMeal meal = p('I ate dal bhat for lunch') as AddMeal;
      expect(meal.mealType, MealType.lunch);
      expect(meal.items.single.name, 'dal bhat');
      expect(meal.items.single.kcal, 520);
    });

    test('"had a samosa and chiya"', () {
      final AddMeal meal = p('had a samosa and chiya') as AddMeal;
      expect(meal.items, hasLength(2));
      expect(
        meal.items.map((MealItem i) => i.name),
        containsAll(<String>['samosa', 'chiya']),
      );
      expect(meal.totalKcal, 350);
    });

    test('"I drank coffee"', () {
      final AddMeal meal = p('I drank coffee') as AddMeal;
      expect(meal.items.single.name, 'coffee');
      expect(meal.items.single.kcal, 5);
    });

    test('"breakfast: poha and milk"', () {
      final AddMeal meal = p('breakfast: poha and milk') as AddMeal;
      expect(meal.mealType, MealType.breakfast);
      expect(
        meal.items.map((MealItem i) => i.name),
        containsAll(<String>['poha', 'milk']),
      );
      expect(meal.totalKcal, 370);
    });

    test('"I had 200 g rice for dinner" keeps nutrition unknown', () {
      final AddMeal meal = p('I had 200 g rice for dinner') as AddMeal;
      expect(meal.mealType, MealType.dinner);
      expect(meal.items.single.name, 'rice');
      expect(meal.hasUnknownItems, isTrue);
      expect(meal.totalKcal, isNull);
    });

    test('"I ate pizza"', () {
      final AddMeal meal = p('I ate pizza') as AddMeal;
      expect(meal.items.single.kcal, 570);
    });

    test('"I had bread and butter" stays one item', () {
      final AddMeal meal = p('I had bread and butter') as AddMeal;
      expect(meal.items, hasLength(1));
      expect(meal.items.single.name, 'bread and butter');
      expect(meal.items.single.kcal, 150);
    });

    test('"I had a mango lassi"', () {
      final AddMeal meal = p('I had a mango lassi') as AddMeal;
      expect(meal.items.single.name, 'mango lassi');
      expect(meal.items.single.kcal, 210);
    });

    test('"I had 2 rotis and curry"', () {
      final AddMeal meal = p('I had 2 rotis and curry') as AddMeal;
      expect(meal.items, hasLength(2));
      expect(meal.items[0].name, 'roti');
      expect(meal.items[0].quantity, 2);
      expect(meal.items[1].name, 'curry');
      expect(meal.hasUnknownItems, isTrue);
    });

    test('"I had 1/2 cup of rice"', () {
      final AddMeal meal = p('I had 1/2 cup of rice') as AddMeal;
      expect(meal.items.single.name, 'rice');
      expect(meal.items.single.quantity, 0.5);
      expect(meal.items.single.kcal, 102.5);
    });

    test('"I drank 2 glasses of milk"', () {
      final AddMeal meal = p('I drank 2 glasses of milk') as AddMeal;
      expect(meal.items.single.name, 'milk');
      expect(meal.items.single.quantity, 2);
      expect(meal.items.single.kcal, 240);
    });

    test('"I ate an apple and a banana"', () {
      final AddMeal meal = p('I ate an apple and a banana') as AddMeal;
      expect(
        meal.items.map((MealItem i) => i.name),
        containsAll(<String>['apple', 'banana']),
      );
      expect(meal.totalKcal, 200);
    });

    test('"lunch was chicken rice bowl"', () {
      final AddMeal meal = p('lunch was chicken rice bowl') as AddMeal;
      expect(meal.mealType, MealType.lunch);
      expect(meal.items.single.name, 'chicken rice bowl');
      expect(meal.items.single.kcal, 520);
    });

    test('"I had sushi for dinner"', () {
      final AddMeal meal = p('I had sushi for dinner') as AddMeal;
      expect(meal.mealType, MealType.dinner);
      expect(meal.items.single.kcal, 300);
    });

    test('"I ate 3 momos"', () {
      final AddMeal meal = p('I ate 3 momos') as AddMeal;
      expect(meal.items.single.name, 'momo');
      expect(meal.items.single.quantity, 3);
      expect(meal.items.single.kcal, 630);
    });

    test('"I had dal and rice"', () {
      final AddMeal meal = p('I had dal and rice') as AddMeal;
      expect(
        meal.items.map((MealItem i) => i.name),
        containsAll(<String>['dal', 'rice']),
      );
      expect(meal.totalKcal, 385);
    });

    test('"I had a samosa"', () {
      final AddMeal meal = p('I had a samosa') as AddMeal;
      expect(meal.items.single.kcal, 260);
    });

    test('"I had something unusual" keeps the unknown name', () {
      final AddMeal meal = p('I had something unusual') as AddMeal;
      expect(meal.hasUnknownItems, isTrue);
      expect(meal.totalKcal, isNull);
    });
  });

  group('AddSpending / AddIncome', () {
    final List<(String, void Function(MoneyResult))> cases =
        <(String, void Function(MoneyResult))>[
          (
            'spent 250 on groceries',
            (MoneyResult m) {
              expect(m, isA<AddSpending>());
              expect(m.amountMinorUnits, 25000);
              expect(m.currency, 'Rs');
              expect(m.category, 'Groceries');
              expect(m.note, 'groceries');
              expect(ymd(m.day), '2025-12-22');
            },
          ),
          (
            'paid 1,200.50 for bus',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 120050);
              expect(m.note, 'bus');
              expect(m.category, 'Transport');
            },
          ),
          (
            'got salary 40000',
            (MoneyResult m) {
              expect(m, isA<AddIncome>());
              expect(m.amountMinorUnits, 4000000);
              expect(m.category, 'Salary');
            },
          ),
          (
            'spent Rs 500 on rent yesterday',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 50000);
              expect(m.note, 'rent');
              expect(m.category, 'Bills');
              expect(ymd(m.day), '2025-12-21');
            },
          ),
          (
            'spent \$20 on coffee',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 2000);
              expect(m.currency, r'$');
              expect(m.category, 'Eating out');
            },
          ),
          (
            'I spent 100 on lunch today',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 10000);
              expect(m.category, 'Eating out');
              expect(ymd(m.day), '2025-12-22');
            },
          ),
          (
            'bought groceries for 800',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 80000);
              expect(m.category, 'Groceries');
            },
          ),
          (
            'spent 450 on lunch',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 45000);
              expect(m.category, 'Eating out');
            },
          ),
          (
            'paid 1200 for groceries',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 120000);
              expect(m.category, 'Groceries');
            },
          ),
          (
            'bought a burger for 300',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 30000);
              expect(m.note, 'burger');
              expect(m.category, 'Eating out');
            },
          ),
          (
            'received 5000 from freelance',
            (MoneyResult m) {
              expect(m, isA<AddIncome>());
              expect(m.amountMinorUnits, 500000);
              expect(m.note, 'freelance');
              expect(m.category, 'Side work');
            },
          ),
          (
            'got paid 45000',
            (MoneyResult m) {
              expect(m, isA<AddIncome>());
              expect(m.amountMinorUnits, 4500000);
              expect(m.category, 'Income');
            },
          ),
          (
            'spent €50 on train',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 5000);
              expect(m.currency, '€');
              expect(m.category, 'Transport');
            },
          ),
          (
            'paid £30 for parking',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 3000);
              expect(m.currency, '£');
              expect(m.category, 'Transport');
            },
          ),
          (
            'spent 75.50 on bus fare',
            (MoneyResult m) {
              expect(m.amountMinorUnits, 7550);
              expect(m.category, 'Transport');
            },
          ),
        ];

    for (final (String text, void Function(MoneyResult) check) in cases) {
      test('"$text"', () {
        final LocalAgentResult result = p(text);
        expect(result, isA<MoneyResult>(), reason: text);
        check(result as MoneyResult);
      });
    }
  });
}
