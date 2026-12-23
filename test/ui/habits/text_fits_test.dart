import 'dart:io';

import 'package:aurora/ui/habits/habits_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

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

void main() {
  setUpAll(_loadFonts);

  for (final double scale in const <double>[1.0, 1.3, 2.0]) {
    testWidgets('a long habit name is shown whole, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = Env();
      addTearDown(env.close);
      const String long = 'Read twenty pages before bed';
      await env.habits.createHabit(name: long, kind: 'check');
      await env.habits.createHabit(name: 'Gym', kind: 'check');
      await tester.pumpWidget(
        habitApp(env, const HabitsPage(), textScale: scale),
      );
      await tester.pumpAndSettle();

      Finder state(String name) => find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(HabitCard),
        ),
        matching: find.text('Not yet'),
      );
      expect(_cut(tester, find.text(long)), isFalse);
      // The state text goes under a long name and stays beside a short one.
      expect(
        tester.getTopLeft(state(long)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text(long)).dy - 1),
      );
      expect(
        tester.getTopLeft(state('Gym')).dx,
        greaterThan(tester.getTopRight(find.text('Gym')).dx),
      );
    });
  }
}
