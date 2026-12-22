import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/money/money_page.dart';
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

Future<Env> _seeded() async {
  final Env env = Env();
  await env.money.addTransaction(
    day: _today,
    kind: 'expense',
    amountMinor: 45000,
    categoryId: 'out',
    note: 'Lunch',
  );
  await env.money.addBill(
    title: 'Rent',
    amountMinor: 1200000,
    dueDay: '2025-12-25',
  );
  return env;
}

void main() {
  testWidgets('money page shows budget, categories, bills and latest', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();

    expect(find.text('Money'), findsOneWidget);
    expect(find.text('December'), findsOneWidget);
    // Limits total Rs 35,000; Rs 450 spent leaves Rs 34,550.
    expect(find.text('Rs 34,550 left'), findsOneWidget);

    // The page is a lazy ListView and scrollUntilVisible only scrolls down,
    // so visit the cards in document order: bills, then categories, latest.
    await _scrollTo(tester, find.text('Bills to pay'));
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Mark paid'), findsOneWidget);

    await _scrollTo(tester, find.text('Where it goes'));
    expect(find.text('Eating out'), findsWidgets);

    await _scrollTo(tester, find.text('Latest'));
    expect(find.text('Lunch'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paying a bill toasts Undo and Undo reverts it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = await _seeded();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Mark paid'));

    await tester.tap(find.text('Mark paid'));
    await _flush(tester);

    expect(find.textContaining('bill paid'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Mark paid'), findsNothing);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.text('Mark paid'), findsOneWidget);
    // Drift streams never finish under the fake clock: runAsync, or use a
    // plain query.
    final List<MoneyTransaction> txs = (await tester.runAsync(
      () => env.money.watchTransactions().first,
    ))!;
    expect(txs.where((MoneyTransaction t) => t.source == 'bill'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add expense sheet saves and Undo removes it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Add expense'));
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '1,200.50');
    await tester.pump();
    await tester.enterText(fields.at(1), 'Pizza');
    await tester.pump();

    // At 2x text the save button sits below the sheet's fold.
    await tester.ensureVisible(find.text('Add Rs 1,200.50'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Rs 1,200.50'));
    await _flush(tester);

    expect(find.textContaining('Pizza added'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    var txs = (await tester.runAsync(
      () => env.money.watchTransactions().first,
    ))!;
    expect(txs, hasLength(1));
    expect(txs.single.note, 'Pizza');
    expect(txs.single.amountMinor, 120050);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();
    txs = (await tester.runAsync(() => env.money.watchTransactions().first))!;
    expect(txs, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('amount errors show under the field', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Add expense'));
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '0');
    await tester.pump();
    await tester.ensureVisible(find.text('Type an amount first'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type an amount first'));
    await tester.pumpAndSettle();
    expect(find.text('The amount must be more than zero.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new category sheet adds a category with a limit', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const MoneyPage()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Where it goes'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('New category'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Pets');
    await tester.pump();
    await tester.ensureVisible(find.text('Add Pets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Pets'));
    await _flush(tester);

    expect(find.textContaining('Pets added'), findsOneWidget);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Pets'));
    expect(find.text('Pets'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('money page fits at 320px 2x text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = await _seeded();
      addTearDown(env.close);

      await tester.pumpWidget(
        _app(env, const MoneyPage(), brightness: brightness),
      );
      await tester.pumpAndSettle();
      expect(find.text('Money'), findsOneWidget);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
