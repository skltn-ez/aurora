import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/web_app/online_gate.dart';
import 'package:aurora/web_app/web_buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart' as web;
import 'support.dart';

void main() {
  testWidgets('opening shows only the background and the face', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.opening),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.byType(AuroraFace), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Welcome back'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sign in has autofill, focuses the first empty field, and Enter sends',
    (WidgetTester tester) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser();
      await pumpOnline(tester, browser: browser, session: web.FakeSession());
      expect(find.text('Welcome back'), findsOneWidget);
      expect(
        find.text('Sign in with the login you made on your phone.'),
        findsOneWidget,
      );
      expect(find.byType(AutofillGroup), findsOneWidget);

      final Finder fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      final TextField email = tester.widget<TextField>(fields.at(0));
      final TextField password = tester.widget<TextField>(fields.at(1));
      expect(email.autofillHints, <String>[AutofillHints.email]);
      expect(password.autofillHints, <String>[AutofillHints.password]);
      expect(email.focusNode!.hasFocus, isTrue);

      await tester.enterText(fields.at(0), ' you@example.com ');
      await tester.enterText(fields.at(1), 'password');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await web.settle(tester);
      expect(browser.signIns, hasLength(1));
      expect(browser.signIns.single.email, 'you@example.com');
      expect(browser.signIns.single.password, 'password');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a wrong login is announced and keeps the email for another try',
    (WidgetTester tester) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser();
      browser.problems['signIn'] = OnlineProblem.wrongLogin;
      await pumpOnline(tester, browser: browser, session: web.FakeSession());
      final Finder fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'you@example.com');
      await tester.enterText(fields.at(1), 'password');
      await tester.tap(find.text('Sign in'));
      await web.settle(tester);
      expect(find.text("That email and password don't match."), findsOneWidget);
      final TextField email = tester.widget<TextField>(fields.at(0));
      expect(email.controller!.text, 'you@example.com');
      expect(tester.takeException(), isNull);
    },
  );

  for (final OnlineProblem problem in OnlineProblem.values) {
    testWidgets('problem ${problem.name} shows its sentence', (
      WidgetTester tester,
    ) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser();
      browser.problems['signIn'] = problem;
      await pumpOnline(tester, browser: browser, session: web.FakeSession());
      final Finder fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'you@example.com');
      await tester.enterText(fields.at(1), 'password');
      await tester.tap(find.text('Sign in'));
      await web.settle(tester);
      expect(find.text(onlineProblemText(problem)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('too many tries disables the button until a field changes', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser();
    browser.problems['signIn'] = OnlineProblem.tooManyTries;
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'you@example.com');
    await tester.enterText(fields.at(1), 'password');
    await tester.tap(find.text('Sign in'));
    await web.settle(tester);
    expect(
      find.text('Too many tries. Wait a few minutes, then try again.'),
      findsOneWidget,
    );
    WebPillButton button() => tester.widget<WebPillButton>(
      find.byWidgetPredicate((Widget w) => w is WebPillButton),
    );
    expect(button().onPressed, isNull);
    await tester.enterText(fields.at(1), 'password2');
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('forgot password shows the tip only for a real email', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser();
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.tap(find.text('Forgot your password?'));
    await web.settle(tester);
    expect(
      find.text('Type your email first, then tap this again.'),
      findsOneWidget,
    );
    expect(browser.forgot, isEmpty);

    await tester.enterText(find.byType(TextField).first, 'you@example.com');
    await tester.tap(find.text('Forgot your password?'));
    await web.settle(tester);
    expect(browser.forgot, <String>['you@example.com']);
    expect(
      find.text(
        'If that email has a login, a link to set a new password is on its '
        'way.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('passphrase asks to stay unlocked and unlocks on Enter', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.passphrase),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('Unlock your data'), findsOneWidget);
    expect(find.text('Stay unlocked here'), findsOneWidget);
    expect(find.text('Only on your own computer'), findsOneWidget);
    final Finder field = find.byType(TextField);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await tester.enterText(field, '  maple river 24  ');
    await tester.tap(find.text('Stay unlocked here'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await web.settle(tester);
    expect(browser.unlocks, hasLength(1));
    expect(browser.unlocks.single.passphrase, 'maple river 24');
    expect(browser.unlocks.single.stay, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short passphrase does not call the service', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.passphrase),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.enterText(find.byType(TextField), 'short');
    await tester.tap(find.text('Unlock'));
    await web.settle(tester);
    expect(browser.unlocks, isEmpty);
    expect(
      find.text("That passphrase didn't open it. Capitals and spaces count."),
      findsOneWidget,
    );
  });

  testWidgets('forgot passphrase points at the phone', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.passphrase),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    await tester.tap(find.text('Forgot your passphrase?'));
    await web.settle(tester);
    expect(
      find.text(
        'You can set a new one on your phone: Settings, Aurora online, '
        'Passphrase.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('loading shows a labelled progress bar', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.loading, progress: 0.62),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('Getting your things'), findsOneWidget);
    expect(find.text('The first time takes a moment.'), findsOneWidget);
    final Semantics bar = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (Widget w) =>
            w is Semantics && w.properties.label == 'Opening your data',
      ),
    );
    expect(bar.properties.value, '62%');
    expect(find.byType(WebPillButton), findsNothing);
  });

  testWidgets('signed out explains what was cleared and returns to sign in', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.signedOut),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('See you soon'), findsOneWidget);
    expect(
      find.text(
        'This browser was signed out from your phone, and its saved data is '
        'cleared. Your phone still has everything.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Sign in again'));
    await web.settle(tester);
    expect(browser.toSignInFrom, <OnlineGate>[OnlineGate.signedOut]);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('email confirmed can be closed', (WidgetTester tester) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.emailConfirmed),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('Email confirmed'), findsOneWidget);
    expect(
      find.text(
        'Go back to Aurora on your phone to choose your passphrase. You can '
        'close this page.',
      ),
      findsOneWidget,
    );
    expect(find.byType(WebPillButton), findsNothing);
  });

  testWidgets('a link too old goes back to sign in', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.linkTooOld),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(find.text('This link is too old'), findsOneWidget);
    await tester.tap(find.text('Go to sign in'));
    await web.settle(tester);
    expect(browser.toSignInFrom, <OnlineGate>[OnlineGate.linkTooOld]);
  });

  testWidgets('a new password must be eight characters and uses autofill', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.newPassword),
    );
    browser.problems['setPassword'] = OnlineProblem.samePassword;
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofillHints, <String>[AutofillHints.newPassword]);
    await tester.enterText(find.byType(TextField), 'short');
    await tester.tap(find.text('Save password'));
    await web.settle(tester);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(browser.passwords, isEmpty);

    await tester.enterText(find.byType(TextField), 'password 24');
    await tester.tap(find.text('Save password'));
    await web.settle(tester);
    expect(browser.passwords, <String>['password 24']);
    expect(
      find.text(onlineProblemText(OnlineProblem.samePassword)),
      findsOneWidget,
    );
  });

  testWidgets('no internet is shown on the sign in page', (
    WidgetTester tester,
  ) async {
    final FakeOnlineBrowser browser = FakeOnlineBrowser(
      const OnlineBrowserState(OnlineGate.signIn, noInternet: true),
    );
    await pumpOnline(tester, browser: browser, session: web.FakeSession());
    expect(
      find.text("There's no internet. Check your connection and try again."),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (
        String name,
        OnlineGate gate,
        Size size,
        double scale,
        Brightness brightness,
      )
      in <(String, OnlineGate, Size, double, Brightness)>[
        (
          'light',
          OnlineGate.signIn,
          const Size(1280, 800),
          1.0,
          Brightness.light,
        ),
        (
          'dark',
          OnlineGate.passphrase,
          const Size(1280, 800),
          1.0,
          Brightness.dark,
        ),
        (
          '600 wide',
          OnlineGate.signIn,
          const Size(600, 800),
          1.0,
          Brightness.light,
        ),
        (
          '860 wide',
          OnlineGate.signIn,
          const Size(860, 800),
          1.0,
          Brightness.light,
        ),
        (
          '1920 wide',
          OnlineGate.signIn,
          const Size(1920, 1080),
          1.0,
          Brightness.light,
        ),
        (
          '2.0 text',
          OnlineGate.signIn,
          const Size(1280, 800),
          2.0,
          Brightness.light,
        ),
      ]) {
    testWidgets('gate fits $name', (WidgetTester tester) async {
      final FakeOnlineBrowser browser = FakeOnlineBrowser(
        OnlineBrowserState(gate, progress: 0.4),
      );
      await pumpOnline(
        tester,
        browser: browser,
        session: web.FakeSession(),
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      expect(find.byType(OnlineGatePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
