import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/money/wish_sheet.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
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

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pumpAndSettle();
}

Future<void> _centre(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Budget 35,000, spent 23,920, 4,000 set aside: 7,080 left. The phone has
/// 16,000 saved, 12,000 of it from November.
Future<String> _worked(Env env) async {
  env.clock.now = DateTime.utc(2025, 11, 10, 9);
  final Wish wish = await env.wishes.addWish(
    name: 'New phone',
    priceMinor: 4000000,
    plan: 'time',
    targetMonth: '2026-06',
  );
  await env.wishes.setAside(wish.id, 1200000);
  env.clock.now = DateTime.utc(2025, 12, 22, 9);
  await env.wishes.setAside(wish.id, 400000);
  await env.money.addTransaction(
    day: '2025-12-10',
    kind: 'expense',
    amountMinor: 2392000,
    categoryId: 'groceries',
  );
  return wish.id;
}

Future<int> _left(WidgetTester tester, Env env) async {
  final MonthBudget budget = (await tester.runAsync(
    () => env.money.monthBudget('2025-12'),
  ))!;
  return budget.leftMinor;
}

void main() {
  testWidgets('Money page shows the Wishlist button, saved row and note', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);
    bool opened = false;

    await tester.pumpWidget(
      _app(env, MoneyPage(onOpenWishlist: () => opened = true)),
    );
    await _settle(tester);

    expect(find.bySemanticsLabel('Wishlist'), findsOneWidget);
    expect(find.textContaining('Expense Rs 23,920'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Saved for wishes Rs 4,000. Open wishlist'),
      findsOneWidget,
    );
    expect(find.text('Saved for wishes'), findsOneWidget);
    expect(find.text('Rs 4,000'), findsOneWidget);
    expect(find.textContaining('Income Rs 0'), findsOneWidget);

    // The bar really shows: its colours fill the full height, and their
    // widths follow the budget.
    final AuroraColors colors = AuroraTheme.of(
      tester.element(find.byType(MoneyPage)),
    ).colors;
    Rect part(Color color) => tester.getRect(
      find.byWidgetPredicate((Widget w) => w is ColoredBox && w.color == color),
    );
    final Rect spent = part(colors.lime);
    final Rect saved = part(colors.saved);
    expect(spent.height, 36);
    expect(saved.height, 36);
    expect(spent.width / saved.width, closeTo(23920 / 4000, 0.5));
    expect(saved.left, greaterThan(spent.right));

    // Tapping the set-aside row opens the Wishlist.
    await tester.tap(find.textContaining('Saved for wishes'));
    await tester.pump();
    expect(opened, isTrue);

    await _scrollTo(tester, find.text('Where it goes'));
    expect(
      find.text(
        'You saved Rs 4,000 for wishes, so there is that much less to spend across these.',
      ),
      findsOneWidget,
    );
    // Category totals and limits did not change.
    expect(find.text('Over by Rs 11,920'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Money page says when money was taken back from wishes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final String id = await _worked(env);
    await env.wishes.takeBack(id, 1600000);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await _settle(tester);

    expect(find.textContaining('Taken back from wishes'), findsOneWidget);
    expect(find.textContaining('Rs 8,000'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wishlist shows the summary, wish card and bought result', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);
    final Wish shoes = await env.wishes.addWish(
      name: 'Running shoes',
      priceMinor: 650000,
      plan: 'time',
      targetMonth: '2025-12',
      savedAlreadyMinor: 650000,
    );
    await env.wishes.buyWish(shoes.id, 620000);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);

    expect(find.text('Wishlist'), findsOneWidget);
    expect(find.text('All set aside for December'), findsOneWidget);
    expect(find.textContaining('Rs 16,000 saved in total'), findsOneWidget);
    expect(find.textContaining('a month for 1 wish'), findsOneWidget);
    expect(find.text('New phone'), findsOneWidget);
    expect(find.text('Rs 16,000 of Rs 40,000'), findsOneWidget);
    expect(find.text('Rs 4,000 a month, ready in June 2026'), findsOneWidget);
    expect(
      find.textContaining('Money you set aside comes out'),
      findsOneWidget,
    );

    await _scrollTo(tester, find.text('Bought'));
    expect(find.text('Running shoes'), findsOneWidget);
    expect(find.text('Rs 6,200, Today'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty Wishlist shows the three ideas and fills the name', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);

    expect(find.text('What are you saving for?'), findsOneWidget);
    expect(find.text('New phone'), findsOneWidget);
    expect(find.text('Headphones'), findsOneWidget);
    expect(find.text('A trip'), findsOneWidget);

    await tester.tap(find.text('Headphones'));
    await tester.pumpAndSettle();
    final TextField name = tester.widget<TextField>(
      find.byType(TextField).at(0),
    );
    expect(name.controller!.text, 'Headphones');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Wish form works out the plan, carries it over and Take N months',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);
      // One wish takes almost all the room, leaving Rs 1,000 for another.
      await env.wishes.addWish(
        name: 'Car',
        priceMinor: 3400000,
        plan: 'amount',
        monthlyMinor: 3400000,
      );

      await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
      await _settle(tester);
      await tester.tap(find.text('Add a wish'));
      await tester.pumpAndSettle();

      // Nothing typed: the save button is off with one clear reason.
      final AuroraPillButton save = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'Add to wishlist'),
      );
      expect(save.onPressed, isNull);
      expect(find.text('Name it first.'), findsOneWidget);

      final Finder fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Desk chair');
      await tester.enterText(fields.at(1), '12,000');
      await tester.enterText(fields.at(2), '2,000');
      await tester.pump();

      expect(
        find.text("This does not touch this month's budget."),
        findsOneWidget,
      );
      // Price 12,000 less 2,000 saved over 6 months rounds up to 1,700 a month.
      expect(
        find.text('Set aside Rs 1,667 a month and you can buy it in May 2026.'),
        findsOneWidget,
      );

      // Switching to By amount carries the worked-out monthly amount over.
      await tester.tap(find.text('By amount'));
      await tester.pump();
      final TextField monthly = tester.widget<TextField>(
        find.byType(TextField).at(3),
      );
      expect(monthly.controller!.text, '1667');

      await tester.enterText(find.byType(TextField).at(3), '1000');
      await tester.pump();
      expect(
        find.text(
          'Set aside Rs 1,000 a month and you can buy it in September 2026.',
        ),
        findsOneWidget,
      );

      // Switching back carries the number of months over.
      await tester.tap(find.text('By time'));
      await tester.pump();
      expect(find.text('10 months'), findsOneWidget);
      expect(find.text('Until September 2026'), findsOneWidget);

      // Pick a month: three months needs 3,400 a month but the room is 1,000.
      await _centre(tester, find.text('Until September 2026'));
      await tester.tap(find.text('Until September 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a month'), findsOneWidget);
      await tester.tap(find.text('February 2026').last);
      await tester.pumpAndSettle();
      expect(find.text('3 months'), findsOneWidget);
      expect(
        find.textContaining(
          'room for about Rs 1,000, so this is Rs 2,334 too much',
        ),
        findsOneWidget,
      );
      expect(find.text('Take 10 months'), findsOneWidget);

      await _centre(tester, find.text('Take 10 months'));
      await tester.tap(find.text('Take 10 months'));
      await tester.pump();
      expect(find.text('10 months'), findsOneWidget);
      expect(find.textContaining('too much'), findsNothing);

      // Save is on now, and Undo removes the wish.
      await tester.tap(
        find.widgetWithText(AuroraPillButton, 'Add to wishlist'),
      );
      await _flush(tester);
      expect(find.text('Desk chair added to your wishlist'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect((await env.wishes.wishes()).length, 2);

      await tester.tap(find.text('Undo'));
      await _flush(tester);
      expect((await env.wishes.wishes()).length, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Wish sheet sets aside 2,000 more to 5,080 left and undoes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();

    expect(find.text('Rs 16,000 of Rs 40,000'), findsWidgets);
    expect(find.text('So far'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Rs 12,000'), findsOneWidget);
    expect(find.text('Rs 4,000'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pump();
    expect(
      find.textContaining("You'd have Rs 5,080 left in this month's budget."),
      findsOneWidget,
    );

    // Going over is still allowed and says so.
    await tester.enterText(find.byType(TextField).first, '8000');
    await tester.pump();
    expect(
      find.textContaining("This puts this month's budget Rs 920 over."),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pump();
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Set aside'));
    await _flush(tester);
    expect(find.text('Rs 2,000 set aside for New phone'), findsOneWidget);
    expect(await _left(tester, env), 508000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(await _left(tester, env), 708000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Deleting the phone returns 16,000 and Undo brings it back', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();

    final Finder delete = find.text('Delete');
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await _flush(tester);
    expect(
      find.text('New phone deleted. Rs 16,000 is back in your budget'),
      findsOneWidget,
    );
    expect(await _left(tester, env), 2308000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(await _left(tester, env), 708000);
    expect((await env.wishes.wishes()).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Buying for 15,000 leaves 8,080 and Undo reverts it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(AuroraPillButton, 'I bought it'));
    await tester.pumpAndSettle();
    expect(find.text('You bought it'), findsOneWidget);
    final TextField paid = tester.widget<TextField>(
      find.byType(TextField).last,
    );
    expect(paid.controller!.text, '40000');

    await tester.enterText(find.byType(TextField), '15000');
    await tester.pump();
    expect(
      find.textContaining('Rs 15,000 comes from what you saved.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('The Rs 1,000 you did not need goes back'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(AuroraPillButton, 'Done'));
    await _flush(tester);
    expect(find.text('New phone bought. Enjoy it!'), findsOneWidget);
    expect(await _left(tester, env), 808000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(await _left(tester, env), 708000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Buying for 40,000 adds a 24,000 expense and ends 16,920 over', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AuroraPillButton, 'I bought it'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'The other Rs 24,000 is an expense this month, under Fun.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Done'));
    await _flush(tester);
    expect(await _left(tester, env), -1692000);

    final List<MoneyTransaction> txs = (await tester.runAsync(
      () => env.money.watchTransactions().first,
    ))!;
    final MoneyTransaction expense = txs.firstWhere(
      (MoneyTransaction t) => t.source == 'wish',
    );
    expect(expense.amountMinor, 2400000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(await _left(tester, env), 708000);
    final List<MoneyTransaction> afterUndo = (await tester.runAsync(
      () => env.money.watchTransactions().first,
    ))!;
    expect(
      afterUndo.where((MoneyTransaction t) => t.source == 'wish'),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('A bought wish sheet shows only its result and Remove', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final String id = await _worked(env);
    await env.wishes.buyWish(id, 4000000);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    unawaited(showWishSheet(tester.element(find.byType(WishlistPage)), id));
    await tester.pumpAndSettle();

    expect(find.text('Bought for Rs 40,000 on Today'), findsOneWidget);
    expect(find.text('Remove'), findsWidgets);
    expect(find.text('Set aside'), findsNothing);
    expect(find.text('I bought it'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('An unknown wish id never crashes', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    unawaited(
      showWishSheet(tester.element(find.byType(WishlistPage)), 'missing-id'),
    );
    await tester.pumpAndSettle();

    expect(find.text('That wish is no longer there.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wish sheet takes money back and shows the new budget left', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Take back'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pump();
    expect(
      find.textContaining("You'd have Rs 9,080 left in this month's budget."),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Take back'));
    await _flush(tester);
    expect(await _left(tester, env), 908000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(await _left(tester, env), 708000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Editing a wish plan hides Saved already and saves with Undo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Edit plan'));
    await tester.pumpAndSettle();

    expect(find.text('Edit plan'), findsWidgets);
    expect(find.text('Saved already'), findsNothing);
    final List<TextField> fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller!.text, 'New phone');
    expect(fields[1].controller!.text, '40000');
    await tester.enterText(find.byType(TextField).at(1), '48,000');
    await tester.pump();
    await _centre(tester, find.widgetWithText(AuroraPillButton, 'Save'));
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Save'));
    await _flush(tester);
    expect(find.text('New phone updated'), findsOneWidget);
    expect(await _left(tester, env), 708000);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    final List<Wish> wishes = await env.wishes.wishes();
    expect(wishes.single.priceMinor, 4000000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Amounts use the saved currency', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);
    await env.settings.setString(SettingKeys.currency, r'$');

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);

    expect(find.text(r'$16,000 of $40,000'), findsOneWidget);
    expect(find.textContaining(r'$4,000 a month'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Removing a bought wish toasts Undo and Undo restores it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final String id = await _worked(env);
    await env.wishes.buyWish(id, 4000000);

    await tester.pumpWidget(_app(env, WishlistPage(onBack: () {})));
    await _settle(tester);
    await _scrollTo(tester, find.text('Bought'));
    await tester.tap(find.text('Remove'));
    await _flush(tester);
    expect(find.text('New phone removed'), findsOneWidget);
    expect((await env.wishes.wishes()), isEmpty);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect((await env.wishes.wishes()), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wishlist still fits at 320 wide with 2.0 text in dark mode', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await _worked(env);

    await tester.pumpWidget(
      _app(
        env,
        WishlistPage(onBack: () {}),
        brightness: Brightness.dark,
        textScale: 2.0,
      ),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);
  });
}
