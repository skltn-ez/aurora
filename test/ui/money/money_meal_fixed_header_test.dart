import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/food/meal_sheet.dart';
import 'package:aurora/ui/money/add_money_sheet.dart';
import 'package:aurora/ui/money/category_sheet.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const String _today = '2025-12-22';

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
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
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

Future<Env> _seeded() async {
  final Env env = Env();
  await env.money.addTransaction(
    day: _today,
    kind: 'expense',
    amountMinor: 45000,
    categoryId: 'out',
    note: 'Lunch',
  );
  return env;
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

/// Lets a tracked write finish without fast-forwarding past the toast's
/// five-second life.
Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// The pinned header's close control. Only the header has this label, so it
/// is also the proof the header did not scroll away.
Finder _close() => find.byIcon(Icons.close).first;

/// The vertical scroller inside the sheet body — not the page's list and not
/// the meal sheet's sideways "Counted as" row.
Finder _bodyScroll() => find
    .descendant(
      of: find.byType(AuroraSheetBody),
      matching: find.byType(Scrollable),
    )
    .first;

void main() {
  testWidgets('add expense sheet keeps its header while the fields scroll', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(411, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    unawaited(showAddMoneySheet(tester.element(find.byType(MoneyPage))));
    await tester.pumpAndSettle();

    expect(find.text('Add expense'), findsWidgets);
    final Offset before = tester.getTopLeft(_close());

    await tester.drag(_bodyScroll(), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(_close()), before);
    expect(find.text('Add expense'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final double scale in <double>[1.0, 2.0]) {
    testWidgets('add expense sheet fits at ${scale}x and saves after scroll', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_app(env, const MoneyPage(), textScale: scale));
      await tester.pumpAndSettle();
      unawaited(showAddMoneySheet(tester.element(find.byType(MoneyPage))));
      await tester.pumpAndSettle();

      expect(find.text('Add expense'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.drag(_bodyScroll(), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField).at(0), '120');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(1), 'Pizza');
      await tester.pumpAndSettle();

      // The main button still works after the fields were scrolled.
      // On a short screen with large text this button scrolls with the fields.
      await tester.ensureVisible(find.textContaining('Add Rs 120'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Add Rs 120'));
      await _flush(tester);

      final List<MoneyTransaction> txs = (await tester.runAsync(
        () => env.db.select(env.db.transactions).get(),
      ))!;
      expect(txs, hasLength(1));
      expect(txs.single.note, 'Pizza');
      expect(txs.single.amountMinor, 12000);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('category sheet keeps its header while the fields scroll', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(411, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    unawaited(showCategorySheet(tester.element(find.byType(MoneyPage))));
    await tester.pumpAndSettle();

    expect(find.text('New category'), findsWidgets);
    final Offset before = tester.getTopLeft(_close());

    await tester.drag(_bodyScroll(), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(_close()), before);
    expect(find.text('New category'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final double scale in <double>[1.0, 2.0]) {
    testWidgets('category sheet fits at ${scale}x and adds after scroll', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_app(env, const MoneyPage(), textScale: scale));
      await tester.pumpAndSettle();
      unawaited(showCategorySheet(tester.element(find.byType(MoneyPage))));
      await tester.pumpAndSettle();

      expect(find.text('New category'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.drag(_bodyScroll(), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField), 'Pets');
      await tester.pumpAndSettle();

      // On a short screen with large text this button scrolls with the fields.
      await tester.ensureVisible(find.text('Add Pets'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Pets'));
      await _flush(tester);

      final List<Category> cats = (await tester.runAsync(
        () => env.db.select(env.db.categories).get(),
      ))!;
      expect(cats.where((Category cat) => cat.name == 'Pets'), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('meal sheet keeps its header while the items scroll', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(411, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final Meal meal = await _lunch(env);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();
    unawaited(showMealSheet(tester.element(find.byType(FoodPage)), meal.id));
    await tester.pumpAndSettle();

    expect(find.text('Lunch'), findsWidgets);
    final Offset before = tester.getTopLeft(_close());

    await tester.drag(_bodyScroll(), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(_close()), before);
    expect(find.text('Lunch'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final double scale in <double>[1.0, 2.0]) {
    testWidgets('meal sheet fits at ${scale}x and Done works after scroll', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);
      final Meal meal = await _lunch(env);

      await tester.pumpWidget(_app(env, const FoodPage(), textScale: scale));
      await tester.pumpAndSettle();
      unawaited(showMealSheet(tester.element(find.byType(FoodPage)), meal.id));
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.drag(_bodyScroll(), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // On a short screen with large text this button scrolls with the fields.
      await tester.ensureVisible(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('meal sheet loading and gone states still show and close', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const FoodPage()));
    await tester.pumpAndSettle();

    // Loading: one frame only, the bundle query has not answered yet.
    unawaited(showMealSheet(tester.element(find.byType(FoodPage)), 'missing'));
    await tester.pump();
    expect(_close(), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(_close());
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsNothing);

    // Gone: the sheet says so and still has a header.
    unawaited(showMealSheet(tester.element(find.byType(FoodPage)), 'missing'));
    await tester.pumpAndSettle();
    expect(find.text('This meal is gone.'), findsOneWidget);
    expect(_close(), findsOneWidget);
    await tester.tap(_close());
    await tester.pumpAndSettle();
    expect(find.text('This meal is gone.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
