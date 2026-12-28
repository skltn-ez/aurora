import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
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

/// The page is a lazy ListView, so below-the-fold cards are not built until
/// scrolled to.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  // scrollUntilVisible stops once the item is built; make sure its center is
  // actually on screen before tapping or asserting.
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Lets a tracked write finish without fast-forwarding past the toast's
/// five-second life: pumpAndSettle alone can age the SnackBar out before we
/// assert on it.
Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// Drag the whole page so every card builds, like the gallery test does.
Future<void> _scrollThrough(WidgetTester tester) async {
  final Finder list = find.byType(ListView);
  expect(list, findsOneWidget);
  for (int step = 0; step < 8; step++) {
    await tester.drag(list, const Offset(0, -700));
    await tester.pump();
  }
  for (int step = 0; step < 8; step++) {
    await tester.drag(list, const Offset(0, 700));
    await tester.pump();
  }
}

Future<Meal> _lunch(Env env) => env.food.createMeal(
  day: _today,
  mealType: 'Lunch',
  items: const <MealItemDraft>[
    MealItemDraft(
      name: 'Rice bowl',
      kcal: 600,
      proteinG: 30,
      carbsG: 80,
      fatG: 20,
    ),
  ],
);

void main() {
  testWidgets('food page shows calories left, macros and today\'s meals', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _lunch(env);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Monday 22 December'), findsOneWidget);
    // Goal 2,100; the bowl has 600 kcal, so 1,500 left.
    expect(find.text('1,500 kcal left'), findsOneWidget);
    expect(find.text('600 of your 2,100 goal'), findsOneWidget);

    await _scrollTo(tester, find.text('Meals'));
    expect(find.text('Rice bowl'), findsOneWidget);
    expect(find.text('600'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty food page offers the talk flow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    bool talked = false;

    await tester.pumpWidget(
      _app(env, FoodPage(onOpenTalk: () => talked = true)),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Nothing logged yet.'));

    await tester.tap(find.text('Tell Aurora what you ate'));
    expect(talked, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('food tip shows only with an open food suggestion', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.suggestions.create(
      kind: 'food',
      title: 'Protein tip',
      body: 'Add dal to lunch.',
    );

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Add dal to lunch.'));
    expect(find.text('Add dal to lunch.'), findsOneWidget);

    // Turning the food-tips setting off hides it.
    await env.settings.setBool(SettingKeys.suggestionsFood, false);
    await tester.pumpAndSettle();
    expect(find.text('Add dal to lunch.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meal sheet steps servings and deletes with Undo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _lunch(env);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Rice bowl'));
    await tester.tap(find.text('Rice bowl'));
    await tester.pumpAndSettle();

    expect(
      find.text('600 kcal, 30 g protein, 80 g carbs, 20 g fat'),
      findsOneWidget,
    );
    expect(find.text('Counted as'), findsOneWidget);

    // One more half serving: 900 kcal for the meal.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('1.5'), findsOneWidget);
    expect(
      find.text('900 kcal, 45 g protein, 120 g carbs, 30 g fat'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await _flush(tester);
    expect(find.textContaining('deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Rice bowl'));
    expect(find.text('Rice bowl'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meal sheet changes the counted-as kind', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final Meal meal = await _lunch(env);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Rice bowl'));
    await tester.tap(find.text('Rice bowl'));
    await tester.pumpAndSettle();

    // The counted-as chips scroll sideways; Snack sits past the fold.
    await tester.ensureVisible(find.text('Snack'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Snack'));
    await tester.pumpAndSettle();
    final Meal updated = await (env.db.select(
      env.db.meals,
    )..where((m) => m.id.equals(meal.id))).getSingle();
    expect(updated.mealType, 'Snack');
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('food page fits at 320px 2x text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);
      await _lunch(env);

      await tester.pumpWidget(
        _app(env, const FoodPage(), brightness: brightness),
      );
      await tester.pumpAndSettle();
      expect(find.text('Food'), findsOneWidget);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
