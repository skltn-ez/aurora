/// The Money, Food, Photo, Insights and Settings screens with names at their
/// longest, at the two smallest phone sizes and both text scales: no overflow
/// and no exception, and the main buttons stay inside the screen.
library;

import 'dart:async';
import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/food/meal_sheet.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/add_money_sheet.dart';
import 'package:aurora/ui/money/category_sheet.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/money/wish_form_sheet.dart';
import 'package:aurora/ui/money/wish_providers.dart';
import 'package:aurora/ui/money/wish_sheet.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/photo/no_photo_reader_sheet.dart';
import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/photo/photo_ports.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../shared/reachable_buttons.dart';
import '../photo/fakes.dart';
import '../talk/fakes.dart';

const String _today = '2025-12-22';

/// One case: the size, the text scale and the brightness it runs at.
class _Case {
  const _Case(this.size, this.scale, this.brightness);

  final Size size;
  final double scale;
  final Brightness brightness;

  String get tag =>
      '${size.width.round()}x${size.height.round()}, ${scale}x, '
      '${brightness.name}';
}

/// 60 letters without a space: the worst case for a row that must shrink.
final String _oneWord = List<String>.filled(60, 'w').join();

/// Five long words: the worst case for a row that may wrap.
const String _fiveWords =
    'Extraordinarily Unnecessarily Complicated Breakfast Cereal Portion';

Widget _app(
  Env env,
  Widget home, {
  required _Case fit,
  KeyStore? keyStore,
  Assistant? assistant,
  PhotoPicker? picker,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (keyStore != null) keyStoreProvider.overrideWithValue(keyStore),
      if (assistant != null) assistantProvider.overrideWithValue(assistant),
      if (picker != null) photoPickerProvider.overrideWithValue(picker),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: fit.brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(fit.scale)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

/// Pumps [home] at the case's size, scale and brightness.
Future<void> _pump(
  WidgetTester tester,
  Env env,
  Widget home, {
  required _Case fit,
  KeyStore? keyStore,
  Assistant? assistant,
  PhotoPicker? picker,
}) async {
  tester.view.physicalSize = fit.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      home,
      fit: fit,
      keyStore: keyStore,
      assistant: assistant,
      picker: picker,
    ),
  );
  await tester.pumpAndSettle();
}

/// Moves every scrollable to its end and back, so lazy lists build their rows
/// and any overflow is raised. It never drags: a drag down closes a sheet.
Future<void> _scrollThrough(WidgetTester tester) async {
  for (final ScrollableState one
      in tester.stateList<ScrollableState>(find.byType(Scrollable)).toList()) {
    while (one.mounted && one.position.extentAfter > 0) {
      final ScrollPosition at = one.position;
      at.jumpTo((at.pixels + 300).clamp(0.0, at.maxScrollExtent));
      await tester.pump();
    }
    if (one.mounted) one.position.jumpTo(0);
    await tester.pump();
  }
  await tester.pumpAndSettle();
  await expectReachableButtonsThroughout(tester, 'this screen');
}

/// A [KeyStore] that accepts any well-formed key and remembers only its last
/// four characters, like the real one must.
class _FakeKeyStore implements KeyStore {
  final Map<String, String> keys = <String, String>{};

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async => Map<String, String>.of(keys);

  @override
  Future<KeySaveResult> save(String providerId, String key) async {
    final String last4 = key.substring(key.length - 4);
    keys[providerId] = last4;
    return KeySaved(last4);
  }

  @override
  Future<void> remove(String providerId) async {
    keys.remove(providerId);
  }

  @override
  Future<bool> test(String providerId) async => keys.containsKey(providerId);
}

/// The id of the category [ _seeded ] made, for the edit-category sheet.
Future<String> _ownCategoryId(Env env) async {
  final List<Category> cats = await env.db.select(env.db.categories).get();
  for (final Category cat in cats) {
    if (!cat.builtin && cat.kind == 'expense') return cat.id;
  }
  throw StateError('no own category was seeded');
}

/// Wishes with names that cannot fit: one active, one ready, one bought.
Future<({String active, String ready})> _seedWishes(Env env) async {
  final Wish active = await env.wishes.addWish(
    name: _oneWord,
    priceMinor: 4000000,
    plan: 'time',
    targetMonth: '2026-06',
    savedAlreadyMinor: 1200000,
    note: _fiveWords,
  );
  final Wish ready = await env.wishes.addWish(
    name: _fiveWords,
    priceMinor: 500000,
    plan: 'amount',
    monthlyMinor: 500000,
    savedAlreadyMinor: 500000,
  );
  final Wish bought = await env.wishes.addWish(
    name: _fiveWords,
    priceMinor: 650000,
    plan: 'time',
    targetMonth: '2026-02',
    savedAlreadyMinor: 650000,
  );
  await env.wishes.buyWish(bought.id, 620000);
  return (active: active.id, ready: ready.id);
}

/// A bill, two spending rows and a meal, all with names that cannot fit.
Future<Env> _seeded() async {
  final Env env = Env();
  await env.money.createCategory(
    name: _fiveWords,
    kind: 'expense',
    monthlyLimitMinor: 500000,
  );
  await env.money.addTransaction(
    day: _today,
    kind: 'expense',
    amountMinor: 123456789,
    note: _oneWord,
  );
  await env.money.addTransaction(
    day: _today,
    kind: 'income',
    amountMinor: 987654321,
    note: _fiveWords,
  );
  await env.money.addBill(
    title: _fiveWords,
    amountMinor: 123456789,
    dueDay: '2025-12-25',
  );
  await env.food.createMeal(
    day: _today,
    mealType: 'Lunch',
    items: const <MealItemDraft>[
      MealItemDraft(
        name: 'Rice bowl with a very long name that keeps going on and on',
        kcal: 500,
        proteinG: 20,
        carbsG: 60,
        fatG: 10,
        servings: 2,
      ),
    ],
  );
  return env;
}

void main() {
  // The real font: the test font is far wider and would report false faults.
  setUpAll(() async {
    final ByteData bytes = ByteData.sublistView(
      File('assets/fonts/AlbertSans.ttf').readAsBytesSync(),
    );
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(bytes))).load();
  });

  // The two worst combinations for width and text: a narrow phone at normal
  // text, and a wider one at the largest scale.
  const List<_Case> cases = <_Case>[
    _Case(Size(360, 740), 1.0, Brightness.light),
    _Case(Size(360, 740), 1.0, Brightness.dark),
    _Case(Size(411, 890), 2.0, Brightness.light),
    _Case(Size(411, 890), 2.0, Brightness.dark),
  ];

  for (final _Case fit in cases) {
    testWidgets('Money page fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Food page fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(
        tester,
        env,
        const FoodPage(onOpenPhoto: _noop, onOpenTalk: _noop),
        fit: fit,
      );
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Add money sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      final MoneyTransaction tx =
          (await env.db.select(env.db.transactions).get()).first;
      await _pump(tester, env, const MoneyPage(), fit: fit);
      unawaited(
        showAddMoneySheet(tester.element(find.byType(MoneyPage)), existing: tx),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('New category sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      unawaited(showCategorySheet(tester.element(find.byType(MoneyPage))));
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Edit category sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      final String id = await _ownCategoryId(env);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      unawaited(
        showCategorySheet(
          tester.element(find.byType(MoneyPage)),
          categoryId: id,
        ),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Meal sheet fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      final String id = (await env.db.select(env.db.meals).get()).first.id;
      await _pump(tester, env, const FoodPage(), fit: fit);
      unawaited(showMealSheet(tester.element(find.byType(FoodPage)), id));
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Insights page fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      await env.suggestions.create(
        kind: 'insight',
        title: _fiveWords,
        body: _oneWord,
      );
      addTearDown(env.close);
      await _pump(tester, env, const InsightsPage(), fit: fit);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings list fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(
        tester,
        env,
        const SettingsPage(),
        fit: fit,
        keyStore: _FakeKeyStore(),
      );
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    for (final String pane in const <String>[
      'cal',
      'keys',
      'goals',
      'money',
      'reminders',
      'today',
      'suggestions',
      'talk',
      'groups',
      'mem',
      'data',
    ]) {
      testWidgets('Settings pane "$pane" fits, ${fit.tag}', (
        WidgetTester tester,
      ) async {
        final Env env = await _seeded();
        addTearDown(env.close);
        await _pump(
          tester,
          env,
          SettingsPage(initialPane: pane),
          fit: fit,
          keyStore: _FakeKeyStore(),
        );
        await _scrollThrough(tester);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Photo gate fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final FakeAssistant assistant = FakeAssistant()
        ..readiness = PhotoReadiness.needsKey;
      await _pump(
        tester,
        env,
        PhotoPage(onClose: _noop, onOpenKeys: _noop, onOpenTalk: _noop),
        fit: fit,
        assistant: assistant,
        picker: FakePhotoPicker(),
      );
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Photo choice fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      await _pump(
        tester,
        env,
        PhotoPage(onClose: _noop, onOpenKeys: _noop, onOpenTalk: _noop),
        fit: fit,
        assistant: FakeAssistant(),
        picker: FakePhotoPicker(),
      );
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('No-photo reader sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      unawaited(
        showNoPhotoReaderSheet(
          tester.element(find.byType(MoneyPage)),
          from: NoPhotoReaderFrom.money,
          onAddKey: _noop,
          onOther: _noop,
        ),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Money keeps its buttons on screen, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      expect(tester.takeException(), isNull);
      _expectOnScreen(tester, 'Add expense', fit.size);
    });

    testWidgets('Food keeps its action on screen, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _pump(tester, env, const FoodPage(onOpenPhoto: _noop), fit: fit);
      expect(tester.takeException(), isNull);
      final Finder photo = find.text('Photograph lunch');
      if (photo.evaluate().isNotEmpty) {
        _expectOnScreen(tester, 'Photograph lunch', fit.size);
      }
    });
  }

  const List<_Case> wishCases = <_Case>[
    _Case(Size(320, 640), 2.0, Brightness.light),
    _Case(Size(320, 640), 2.0, Brightness.dark),
  ];

  for (final _Case fit in wishCases) {
    testWidgets('Money page with wish savings fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _seedWishes(env);
      await _pump(tester, env, const MoneyPage(), fit: fit);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Wishlist page fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _seedWishes(env);
      await _pump(tester, env, WishlistPage(onBack: _noop), fit: fit);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Wish form sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _seedWishes(env);
      await _pump(tester, env, WishlistPage(onBack: _noop), fit: fit);
      unawaited(showWishFormSheet(tester.element(find.byType(WishlistPage))));
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Wish sheet fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      final ({String active, String ready}) ids = await _seedWishes(env);
      await _pump(tester, env, WishlistPage(onBack: _noop), fit: fit);
      unawaited(
        showWishSheet(tester.element(find.byType(WishlistPage)), ids.active),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Buy wish sheet fits, ${fit.tag}', (WidgetTester tester) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      final ({String active, String ready}) ids = await _seedWishes(env);
      await _pump(tester, env, WishlistPage(onBack: _noop), fit: fit);
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(WishlistPage)),
      );
      final WishlistData data = (await tester.runAsync(
        () => container.read(wishlistProvider.future),
      ))!;
      final WishView view = wishViewOf(data, ids.ready)!;
      unawaited(
        showWishBuySheet(tester.element(find.byType(WishlistPage)), view),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bought wish sheet fits, ${fit.tag}', (
      WidgetTester tester,
    ) async {
      final Env env = await _seeded();
      addTearDown(env.close);
      await _seedWishes(env);
      final List<Wish> wishes = await env.wishes.wishes();
      final Wish bought = wishes.firstWhere((Wish w) => w.doneDay != null);
      await _pump(tester, env, WishlistPage(onBack: _noop), fit: fit);
      unawaited(
        showWishSheet(tester.element(find.byType(WishlistPage)), bought.id),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }
}

/// Fails when [label] has a box that leaves the screen's bottom edge.
void _expectOnScreen(WidgetTester tester, String label, Size size) {
  final Finder finder = find.text(label);
  expect(finder, findsWidgets, reason: '"$label" is drawn');
  for (final Element e in finder.evaluate()) {
    final Rect rect = tester.getRect(find.byWidget(e.widget));
    expect(
      rect.bottom,
      lessThanOrEqualTo(size.height + 1),
      reason: '"$label" stays inside the screen',
    );
    expect(
      rect.top,
      greaterThanOrEqualTo(-1),
      reason: '"$label" stays inside the screen',
    );
  }
}

void _noop() {}
