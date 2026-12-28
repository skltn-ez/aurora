import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/custom_food_sheet.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const String _today = '2025-12-22';

Widget _app(Env env, Widget home, {Brightness brightness = Brightness.light}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

/// A plain page with one button, so a test can open the sheet on its own.
Widget _sheetHost(
  Env env, {
  MealItem? item,
  double scale = 1,
  Brightness brightness = Brightness.light,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        );
      },
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Center(
            child: AuroraPillButton(
              label: 'Open',
              onPressed: () => showCustomFoodSheet(context, item: item),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lets a tracked write finish without ageing the toast out.
Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// The Food page is a lazy ListView, so below-the-fold cards need scrolling.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

Future<Meal> _mealWithRice(Env env) => env.food.createMeal(
  day: _today,
  mealType: 'Lunch',
  items: const <MealItemDraft>[
    MealItemDraft(
      name: 'Rice bowl',
      kcal: 600,
      proteinG: 30,
      carbsG: 80.3,
      fatG: 20,
      servings: 2,
    ),
  ],
);

Future<MealItem> _onlyItem(Env env) async =>
    (await env.db.select(env.db.mealItems).get()).single;

Future<void> _openFromPage(WidgetTester tester) async {
  await _scrollTo(tester, find.text('Add food yourself'));
  await tester.tap(find.text('Add food yourself'));
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String name = 'Redbull',
  String amount = '330 ml',
  String kcal = '150',
  String protein = '0',
  String carbs = '38',
  String fat = '0',
}) async {
  if (name.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Food name'), name);
  }
  if (amount.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Amount'), amount);
  }
  if (kcal.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Calories'), kcal);
  }
  if (protein.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Protein in grams'), protein);
  }
  if (carbs.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Carbs in grams'), carbs);
  }
  if (fat.isNotEmpty) {
    await tester.enterText(find.bySemanticsLabel('Fat in grams'), fat);
  }
  await tester.pump();
}

void main() {
  testWidgets('Add food yourself shows with and without meals', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Add food yourself'));
    expect(find.text('Add food yourself'), findsOneWidget);

    await _mealWithRice(env);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Add food yourself'));
    expect(find.text('Add food yourself'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'adding a food saves exactly what was typed and Undo removes it',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_app(env, const FoodPage()));
      await tester.pumpAndSettle();
      await _openFromPage(tester);

      expect(find.text('Add food'), findsOneWidget);
      expect(
        find.text('Type the totals for the amount you had.'),
        findsOneWidget,
      );

      await _fill(tester);
      // 09:00 counts as Breakfast by the time-of-day rule; pick Snack.
      await _scrollTo(tester, find.text('Snack'));
      await tester.tap(find.text('Snack'));
      await tester.pump();

      await tester.tap(find.text('Add'));
      await _flush(tester);
      await tester.pumpAndSettle();

      final MealItem item = await _onlyItem(env);
      expect(item.name, 'Redbull, 330 ml');
      expect(item.kcal, 150);
      expect(item.proteinG, 0);
      expect(item.carbsG, 38);
      expect(item.fatG, 0);
      expect(item.servings, 1);

      final Meal meal = (await env.db.select(env.db.meals).get()).single;
      expect(meal.mealType, 'Snack');
      expect(meal.source, 'user');
      expect(meal.day, _today);

      expect(find.text('Redbull added to snack'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await _flush(tester);
      await tester.pumpAndSettle();
      expect((await env.db.select(env.db.mealItems).get()).length, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a missing name is an error and saves nothing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_sheetHost(env));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await _fill(tester, name: '');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Give the food a name.'), findsOneWidget);
    expect((await env.db.select(env.db.meals).get()).length, 0);
    expect(find.text('Add food'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calories outside 0 to 5000 and missing calories are errors', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_sheetHost(env));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    for (final String bad in <String>['5001', '-1', 'lots', '']) {
      await _fill(tester, kcal: bad);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(
        find.text('Type the calories, from 0 to 5000.'),
        findsOneWidget,
        reason: 'kcal "$bad"',
      );
    }
    expect((await env.db.select(env.db.meals).get()).length, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('macros outside 0 to 500 g are an error', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_sheetHost(env));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    for (final (String protein, String carbs) in <(String, String)>[
      ('501', '38'),
      ('0', '501'),
      ('0', '-2'),
      ('0', 'some'),
    ]) {
      await _fill(tester, protein: protein, carbs: carbs);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(
        find.text('Protein, carbs and fat go from 0 to 500 g.'),
        findsOneWidget,
        reason: 'protein "$protein", carbs "$carbs"',
      );
    }
    expect((await env.db.select(env.db.meals).get()).length, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a comma counts as a decimal point', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_sheetHost(env));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await _fill(
      tester,
      name: 'Yoghurt',
      amount: '',
      kcal: '120',
      protein: '4,5',
      carbs: '9,2',
      fat: '2,1',
    );
    await tester.tap(find.text('Add'));
    await _flush(tester);
    await tester.pumpAndSettle();

    final MealItem item = await _onlyItem(env);
    expect(item.name, 'Yoghurt');
    expect(item.proteinG, 4.5);
    expect(item.carbsG, 9.2);
    expect(item.fatG, 2.1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a double tap on Add saves one meal', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_sheetHost(env));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await _fill(tester);
    final Finder add = find.text('Add');
    await tester.tap(add);
    await tester.tap(add, warnIfMissed: false);
    await _flush(tester);
    await tester.pumpAndSettle();

    expect((await env.db.select(env.db.meals).get()).length, 1);
    expect((await env.db.select(env.db.mealItems).get()).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('change values keeps the servings and Undo restores them', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _mealWithRice(env);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Rice bowl'));
    await tester.tap(find.text('Rice bowl'));
    await tester.pumpAndSettle();

    expect(find.text('Change values'), findsOneWidget);
    await tester.tap(find.text('Change values'));
    await tester.pumpAndSettle();

    expect(find.text('For 1 serving.'), findsOneWidget);
    expect(find.bySemanticsLabel('Amount'), findsNothing);
    // Only the meal sheet behind it still has the meal kinds.
    expect(find.text('Counted as'), findsOneWidget);
    // Prefilled, and without a trailing `.0`.
    expect(find.widgetWithText(TextField, 'Rice bowl'), findsOneWidget);
    expect(find.widgetWithText(TextField, '600'), findsOneWidget);
    expect(find.widgetWithText(TextField, '80.3'), findsOneWidget);

    await tester.enterText(find.bySemanticsLabel('Calories'), '700');
    await tester.enterText(find.bySemanticsLabel('Protein in grams'), '35');
    await tester.enterText(find.bySemanticsLabel('Carbs in grams'), '');
    await tester.enterText(find.bySemanticsLabel('Fat in grams'), '22,5');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await _flush(tester);
    await tester.pumpAndSettle();

    final MealItem changed = await _onlyItem(env);
    expect(changed.name, 'Rice bowl');
    expect(changed.kcal, 700);
    expect(changed.proteinG, 35);
    // Emptied macros mean 0.
    expect(changed.carbsG, 0);
    expect(changed.fatG, 22.5);
    expect(changed.servings, 2);

    expect(find.text('Rice bowl changed'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();

    final MealItem back = await _onlyItem(env);
    expect(back.kcal, 600);
    expect(back.proteinG, 30);
    expect(back.carbsG, 80.3);
    expect(back.fatG, 20);
    expect(back.servings, 2);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    for (final bool change in <bool>[false, true]) {
      testWidgets('sheet fits at 320px 2x text in ${brightness.name} '
          '(${change ? 'change' : 'add'})', (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final Env env = Env();
        addTearDown(env.close);
        await _mealWithRice(env);
        final MealItem item = await _onlyItem(env);

        await tester.pumpWidget(
          _sheetHost(
            env,
            item: change ? item : null,
            scale: 2,
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(
          find.text(change ? 'Change values' : 'Add food'),
          findsOneWidget,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
