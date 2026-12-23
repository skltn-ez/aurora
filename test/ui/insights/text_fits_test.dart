import 'dart:io';

import 'package:aurora/ui/insights/insights_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(_loadFonts);

  for (final double scale in const <double>[1.0, 1.3, 2.0]) {
    testWidgets('all four tabs have one text size, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = Env();
      addTearDown(env.close);
      await tester.pumpWidget(
        habitApp(env, const InsightsPage(), textScale: scale),
      );
      await tester.pumpAndSettle();

      final List<double> heights = <double>[
        for (final String tab in <String>[
          'Tasks',
          'Habits',
          'Calories',
          'Money',
        ])
          tester.getRect(find.text(tab).first).height,
      ];
      for (final double height in heights) {
        expect(height, moreOrLessEquals(heights.first, epsilon: 0.6));
      }
    });
  }
}
