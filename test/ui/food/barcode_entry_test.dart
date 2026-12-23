import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home) => ProviderScope(
  overrides: [
    databaseProvider.overrideWithValue(env.db),
    appClockProvider.overrideWithValue(env.ctx),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AuroraThemeData.light(),
    home: Scaffold(body: home),
  ),
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Scan barcode sits next to the photo button', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    bool scanned = false;

    await tester.pumpWidget(
      _app(
        env,
        FoodPage(onOpenPhoto: () {}, onScanBarcode: () => scanned = true),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Scan barcode'));

    expect(find.text('Photograph lunch'), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    final double photoTop = tester.getTopLeft(find.text('Photograph lunch')).dy;
    final double scanTop = tester.getTopLeft(find.text('Scan barcode')).dy;
    expect((photoTop - scanTop).abs(), lessThan(2));

    await tester.tap(find.text('Scan barcode'));
    expect(scanned, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Scan barcode stays reachable with meals already logged', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.food.createMeal(
      day: env.ctx.today(),
      mealType: 'Lunch',
      items: const <MealItemDraft>[
        MealItemDraft(name: 'Sample bowl', kcal: 400),
      ],
    );
    bool scanned = false;

    await tester.pumpWidget(
      _app(env, FoodPage(onScanBarcode: () => scanned = true)),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Scan barcode'));

    // Lunch is logged, so the photo button is gone but scanning is not.
    expect(find.text('Photograph lunch'), findsNothing);
    expect(find.text('Scan barcode'), findsOneWidget);

    await tester.tap(find.text('Scan barcode'));
    expect(scanned, isTrue);
    expect(tester.takeException(), isNull);
  });
}
