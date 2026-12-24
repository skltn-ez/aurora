import 'package:aurora/link/link_ports.dart';
import 'package:aurora/web_app/browser_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Future<FakeBrowserLink> pumpGate(
  WidgetTester tester,
  BrowserLinkState state, {
  Brightness brightness = Brightness.light,
}) async {
  useDesktop(tester, brightness: brightness);
  final FakeBrowserLink link = FakeBrowserLink(state);
  addTearDown(link.close);
  await tester.pumpWidget(
    BrowserApp(link: link, openSession: (BrowserLink _) => null),
  );
  await settle(tester);
  return link;
}

void main() {
  testWidgets(
    'the code gate formats digits, takes a paste and Enter connects',
    (WidgetTester tester) async {
      final FakeBrowserLink link = await pumpGate(
        tester,
        const BrowserLinkState(BrowserLinkStage.code),
      );
      expect(find.text('Hello there'), findsOneWidget);
      expect(find.text('000 000'), findsOneWidget);
      final Finder field = find.byType(TextField);
      expect(tester.widget<TextField>(field).autofocus, isTrue);

      await tester.enterText(field, '482913');
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, '482 913');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(link.connects, <String>['482913']);
    },
  );

  testWidgets('pasting a code with spaces keeps only six digits', (
    WidgetTester tester,
  ) async {
    final FakeBrowserLink link = await pumpGate(
      tester,
      const BrowserLinkState(BrowserLinkStage.code),
    );
    await tester.enterText(find.byType(TextField), ' 48 2-91 3 9');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '482 913',
    );
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(link.connects, <String>['482913']);
  });

  testWidgets('the wrong code message shows under the box', (
    WidgetTester tester,
  ) async {
    await pumpGate(tester, const BrowserLinkState(BrowserLinkStage.wrongCode));
    expect(find.textContaining("That code didn't work."), findsOneWidget);
    expect(find.textContaining('Codes change every 5 minutes'), findsOneWidget);
  });

  testWidgets('the wait stage counts down and keeps Connect off', (
    WidgetTester tester,
  ) async {
    await pumpGate(
      tester,
      const BrowserLinkState(BrowserLinkStage.wait, waitSeconds: 3),
    );
    expect(
      find.text('Too many wrong codes. Try again in 3 seconds.'),
      findsOneWidget,
    );
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Too many wrong codes. Try again in 2 seconds.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Too many wrong codes.'), findsNothing);
  });

  testWidgets('connecting shows Connecting and cannot submit again', (
    WidgetTester tester,
  ) async {
    await pumpGate(tester, const BrowserLinkState(BrowserLinkStage.connecting));
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('turned off shows See you soon and Try again asks the phone', (
    WidgetTester tester,
  ) async {
    final FakeBrowserLink link = await pumpGate(
      tester,
      const BrowserLinkState(BrowserLinkStage.off),
    );
    expect(find.text('See you soon'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(link.retries, 1);
  });

  testWidgets('the gate follows the browser preference before linking', (
    WidgetTester tester,
  ) async {
    await pumpGate(
      tester,
      const BrowserLinkState(BrowserLinkStage.code),
      brightness: Brightness.dark,
    );
    final MaterialApp app = tester.widget<MaterialApp>(
      find.byType(MaterialApp),
    );
    expect(app.theme!.brightness, Brightness.dark);
  });
}
