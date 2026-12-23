import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../habits/habit_test_support.dart' show habitApp;

/// The real font: the test font is far wider.
Future<void> _loadFonts() async {
  for (final (String name, String file) in const <(String, String)>[
    ('Albert Sans', 'AlbertSans.ttf'),
    ('Yellowtail', 'Yellowtail-Regular.ttf'),
  ]) {
    final ByteData bytes = ByteData.sublistView(
      File('assets/fonts/$file').readAsBytesSync(),
    );
    await (FontLoader(name)..addFont(Future<ByteData>.value(bytes))).load();
  }
}

/// True when the text is cut with "...".
bool _cut(WidgetTester tester, Finder text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The y of every line a text takes.
int _lines(WidgetTester tester, Finder text) {
  final RenderParagraph p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  return p
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: p.text.toPlainText().length),
      )
      .map((TextBox b) => (b.bottom / 4).round())
      .toSet()
      .length;
}

void main() {
  setUpAll(_loadFonts);

  for (final double scale in const <double>[1.0, 1.3, 2.0]) {
    testWidgets('Money keeps its totals apart and names whole, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = Env();
      addTearDown(env.close);
      const String name = 'Presents and parties';
      final Category own = await env.money.createCategory(
        name: name,
        kind: 'expense',
        monthlyLimitMinor: 500000,
      );
      await env.money.addTransaction(
        day: '2025-12-22',
        kind: 'expense',
        amountMinor: 12345600,
        categoryId: own.id,
      );
      await env.money.addTransaction(
        day: '2025-12-22',
        kind: 'income',
        amountMinor: 9500000,
      );
      await tester.pumpWidget(
        habitApp(env, const MoneyPage(), textScale: scale),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final Finder expense = find.textContaining('Expense Rs').first;
      final Finder income = find.textContaining('Income Rs').first;
      expect(_lines(tester, expense), 1);
      expect(_lines(tester, income), 1);
      final Rect a = tester.getRect(expense);
      final Rect b = tester.getRect(income);
      if (b.top < a.bottom) {
        expect(b.left - a.right, greaterThanOrEqualTo(12));
      } else {
        expect(b.left, a.left);
      }

      await tester.scrollUntilVisible(
        find.text(name).first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(_cut(tester, find.text(name).first), isFalse);
    });

    testWidgets('Food values stay on one line, all one size, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = Env();
      addTearDown(env.close);
      await env.food.createMeal(
        day: '2025-12-22',
        mealType: 'Lunch',
        items: const <MealItemDraft>[
          MealItemDraft(
            name: 'Dal bhat',
            kcal: 640,
            proteinG: 122,
            carbsG: 198,
            fatG: 14,
            servings: 1,
          ),
        ],
      );
      await tester.pumpWidget(
        habitApp(env, const FoodPage(), textScale: scale),
      );
      await tester.pumpAndSettle();

      final Set<double> heights = <double>{};
      for (final String end in <String>[' / 120 g', ' / 240 g', ' / 70 g']) {
        final Finder value = find.textContaining(end);
        expect(_lines(tester, value), 1, reason: end);
        heights.add(tester.getRect(value).height.roundToDouble());
      }
      expect(heights, hasLength(1));
    });
  }
}
