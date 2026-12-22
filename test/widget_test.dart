import 'package:aurora/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, Brightness brightness) async {
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(const ProviderScope(child: AuroraApp()));
    await tester.pumpAndSettle();
  }

  testWidgets('starts in light mode without errors', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester, Brightness.light);

    expect(tester.takeException(), isNull);
    expect(find.text('Aurora'), findsOneWidget);

    final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AuroraApp.lightGround);
  });

  testWidgets('starts in dark mode without errors', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester, Brightness.dark);

    expect(tester.takeException(), isNull);
    expect(find.text('Aurora'), findsOneWidget);

    final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AuroraApp.darkGround);
  });
}
