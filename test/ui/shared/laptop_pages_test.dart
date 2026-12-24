/// Every D page under the laptop layout at the two laptop widths, both looks,
/// both text scales and empty and full data: no overflow and the laptop
/// controls stay while phone-only ones are gone.
library;

import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/barcode/barcode_scan_page.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const String _today = '2025-12-22';

void _noop() {}

Future<void> _seed(Env env) async {
  final TaskGroup work = await env.groups.createGroup(
    name: 'Work',
    color: kGroupColors.first.$2,
  );
  await env.tasks.createTask(
    title: 'Call mum about the weekend',
    day: _today,
    timeMinutes: 9 * 60 + 30,
    groupId: work.id,
  );
  await env.tasks.createTask(title: 'Water plants', day: _today);
  await env.tasks.createTask(
    title: 'Send the invoices',
    day: '2025-12-23',
    timeMinutes: 10 * 60,
  );
  await env.calendar.upsertEvent(
    title: 'Team meeting',
    day: _today,
    startMinutes: 10 * 60,
    endMinutes: 11 * 60,
    source: 'phone',
  );
  await env.habits.createHabit(name: 'Read', kind: 'check');
  await env.habits.createHabit(
    name: 'Water',
    kind: 'count',
    goal: 8,
    unit: 'glasses',
  );
  await env.habits.createHabit(
    name: 'Morning routine',
    kind: 'steps',
    steps: const <String>['Stretch', 'Coffee'],
  );
  await env.food.createMeal(
    day: _today,
    mealType: 'Breakfast',
    items: const <MealItemDraft>[
      MealItemDraft(
        name: 'Porridge with berries',
        kcal: 350,
        proteinG: 14,
        carbsG: 55,
        fatG: 8,
        servings: 1,
      ),
    ],
  );
  await env.money.createCategory(
    name: 'Groceries',
    kind: 'expense',
    monthlyLimitMinor: 300000,
  );
  await env.money.addTransaction(
    day: _today,
    kind: 'expense',
    amountMinor: 45200,
    note: 'Groceries',
  );
  await env.money.addTransaction(
    day: _today,
    kind: 'income',
    amountMinor: 500000,
    note: 'Salary',
  );
  await env.money.addBill(
    title: 'Electricity',
    amountMinor: 85000,
    dueDay: '2025-12-25',
  );
  await env.wishes.addWish(
    name: 'New desk chair',
    priceMinor: 1200000,
    plan: 'time',
    targetMonth: '2026-06',
    savedAlreadyMinor: 200000,
  );
}

Widget _page(String name) {
  return switch (name) {
    'Today' => const TodayPage(habitsSection: TodayHabitsContent()),
    'Agenda' => const AgendaPage(
      onBack: _noop,
      onOpenCalendars: _noop,
      onSyncNow: _noop,
    ),
    'Habits' => const HabitsPage(),
    'Food' => const FoodPage(onOpenPhoto: _noop, onOpenTalk: _noop),
    'Money' => const MoneyPage(onScanReceipt: _noop, onOpenWishlist: _noop),
    'Wishlist' => const WishlistPage(),
    'Insights' => const InsightsPage(),
    _ => throw StateError('unknown page $name'),
  };
}

Widget _app(
  Env env,
  Widget home, {
  required Brightness brightness,
  required double scale,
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
      home: LaptopLayout(child: Scaffold(body: home)),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Env env,
  Widget home, {
  required Size size,
  required Brightness brightness,
  required double scale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(env, home, brightness: brightness, scale: scale),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollThrough(WidgetTester tester) async {
  for (final ScrollableState one
      in tester.stateList<ScrollableState>(find.byType(Scrollable)).toList()) {
    while (one.mounted && one.position.extentAfter > 0) {
      final ScrollPosition at = one.position;
      at.jumpTo((at.pixels + 350).clamp(0.0, at.maxScrollExtent));
      await tester.pump();
    }
    if (one.mounted) one.position.jumpTo(0);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final ByteData bytes = ByteData.sublistView(
      File('assets/fonts/AlbertSans.ttf').readAsBytesSync(),
    );
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(bytes))).load();
  });

  const List<String> pages = <String>[
    'Today',
    'Agenda',
    'Habits',
    'Food',
    'Money',
    'Wishlist',
    'Insights',
  ];

  for (final String page in pages) {
    testWidgets('$page page fits in the laptop layout', (
      WidgetTester tester,
    ) async {
      final Env full = Env();
      addTearDown(full.close);
      await _seed(full);

      final List<({Size size, double scale, Brightness brightness, bool full})>
      cases = <({Size size, double scale, Brightness brightness, bool full})>[
        for (final Brightness b in Brightness.values)
          for (final bool all in <bool>[
            false,
            true,
          ]) ...<({Size size, double scale, Brightness brightness, bool full})>[
            (size: const Size(716, 800), scale: 1, brightness: b, full: all),
            (size: const Size(1350, 1000), scale: 1, brightness: b, full: all),
            if (all)
              (size: const Size(716, 800), scale: 2, brightness: b, full: true),
          ],
      ];

      for (final one in cases) {
        final Env env = one.full ? full : Env();
        if (!one.full) addTearDown(env.close);
        await _pump(
          tester,
          env,
          _page(page),
          size: one.size,
          brightness: one.brightness,
          scale: one.scale,
        );
        await _scrollThrough(tester);
        expect(
          tester.takeException(),
          isNull,
          reason:
              '$page at ${one.size.width.toInt()}x${one.size.height.toInt()}, '
              '${one.scale}x, ${one.brightness.name}, '
              '${one.full ? 'full' : 'empty'}',
        );
      }
    });
  }

  testWidgets('laptop barcode scanning opens typing instead of the camera', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pump(
      tester,
      env,
      const BarcodeScanPage(onClose: _noop),
      size: const Size(716, 800),
      brightness: Brightness.light,
      scale: 1,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('The number is printed under the barcode.'),
      findsOneWidget,
    );
    expect(find.text('Find food'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('laptop pages keep the right controls', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _seed(env);

    Future<void> check(String name, void Function() verify) async {
      await _pump(
        tester,
        env,
        _page(name),
        size: const Size(716, 800),
        brightness: Brightness.light,
        scale: 1,
      );
      verify();
      expect(tester.takeException(), isNull, reason: name);
    }

    await check('Today', () {
      expect(find.bySemanticsLabel('Take a food photo'), findsNothing);
      expect(find.bySemanticsLabel('Settings'), findsNothing);
      expect(find.text('Today'), findsWidgets);
    });
    await check('Agenda', () {
      expect(find.bySemanticsLabel('Back to Today'), findsNothing);
      expect(
        find.text('Sync now').evaluate().length +
            find.text('Connect').evaluate().length,
        1,
      );
    });
    await check('Habits', () {
      expect(find.bySemanticsLabel('Back to Today'), findsNothing);
      expect(find.text('New habit'), findsOneWidget);
    });
    await check('Food', () {
      expect(find.text('Add a photo of lunch'), findsOneWidget);
      expect(find.text('Type a barcode number'), findsOneWidget);
      expect(find.text('Scan barcode'), findsNothing);
    });
    await check('Money', () {
      expect(find.text('Add expense'), findsOneWidget);
      expect(find.text('Add a receipt'), findsOneWidget);
    });
    await check('Wishlist', () {
      expect(find.bySemanticsLabel('Back to Money'), findsNothing);
      expect(find.text('Add a wish'), findsOneWidget);
    });
    await check('Insights', () {
      expect(find.text('Insights'), findsWidgets);
    });
  });
}
