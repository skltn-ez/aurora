import 'dart:async';

import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/settings/online/online_sheet.dart';
import 'package:aurora/ui/settings/online/online_text.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/helpers.dart';
import 'fake_online_account.dart';
import 'online_test_app.dart';

Future<void> _open(
  WidgetTester tester,
  Env env,
  FakeOnlineAccount account,
  OnlineStart start, {
  Brightness brightness = Brightness.light,
  AuroraLook look = AuroraLook.aurora,
  double textScale = 1,
  double keyboard = 0,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    onlineTestApp(
      env,
      account: account,
      brightness: brightness,
      look: look,
      textScale: textScale,
      keyboard: keyboard,
      home: Builder(
        builder: (BuildContext context) => Center(
          child: TextButton(
            onPressed: () =>
                showOnlineSheet(context, account: account, start: start),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, int field, String text) async {
  await tester.enterText(find.byType(TextField).at(field), text);
  await tester.pump();
}

void main() {
  test('every problem has its plain text', () {
    expect(
      onlineProblemText(OnlineProblem.closed),
      'New logins are switched off.',
    );
    expect(
      onlineProblemText(OnlineProblem.tooManyTries),
      'Too many tries. Wait a few minutes, then try again.',
    );
    expect(
      onlineProblemText(OnlineProblem.offline),
      "You're offline. Try again when you have internet.",
    );
    expect(
      onlineProblemText(OnlineProblem.service),
      "The online service didn't answer. Try again in a moment.",
    );
    expect(
      onlineProblemText(OnlineProblem.notConfirmed),
      'Open the link in the email first.',
    );
    expect(
      onlineProblemText(OnlineProblem.newerApp),
      'This copy was made by a newer Aurora. Update this one first.',
    );
    expect(
      onlineProblemText(OnlineProblem.clock),
      "This phone's date or time is wrong. Set it right first.",
    );
    expect(
      onlineProblemText(OnlineProblem.wrongLogin),
      "That email and password don't match.",
    );
    expect(
      onlineProblemText(OnlineProblem.wrongPassphrase),
      "That passphrase didn't open it. Capitals and spaces count.",
    );
    expect(
      onlineProblemText(OnlineProblem.samePassword),
      'This is your login password. Pick something else, because the '
      'password is sent when you sign in and the passphrase never is.',
    );
    for (final OnlineProblem p in OnlineProblem.values) {
      expect(onlineProblemText(p), isNotEmpty, reason: p.name);
    }
  });

  testWidgets('login checks the email and password and keeps fields usable', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      found: OnlineFound.nothing,
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.newAccount);

    final SemanticsHandle handle = tester.ensureSemantics();

    expect(find.text('Create your login'), findsOneWidget);
    expect(find.bySemanticsLabel('Email'), findsWidgets);
    expect(find.bySemanticsLabel('Password'), findsWidgets);
    final TextField password = tester.widget<TextField>(
      find.byType(TextField).at(1),
    );
    expect(password.obscureText, isTrue);
    expect(password.autocorrect, isFalse);
    expect(password.enableSuggestions, isFalse);
    expect(password.autofillHints, <String>[AutofillHints.newPassword]);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Type your full email address.'), findsOneWidget);
    final SemanticsNode error = tester.getSemantics(
      find.text('Type your full email address.'),
    );
    expect(error.flagsCollection.isLiveRegion, isTrue);

    await _enter(tester, 0, 'me@example.com');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(account.calls, isEmpty);
    handle.dispose();
  });

  testWidgets('a new login makes the link, then the first copy', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      found: OnlineFound.nothing,
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.newAccount);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(account.calls, contains('createLogin'));
    expect(account.email, 'me@example.com');
    expect(find.text('Check your email'), findsOneWidget);
    expect(
      find.text(
        'I sent a link to me@example.com. Open it, then come back here.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Send it again'));
    await tester.pumpAndSettle();
    expect(account.calls, contains('sendLinkAgain'));
    expect(find.text('Sent again. It can take a minute.'), findsOneWidget);

    await tester.tap(find.text("I've opened it"));
    await tester.pumpAndSettle();
    expect(account.calls, contains('signIn'));
    expect(find.text('Choose a passphrase'), findsOneWidget);

    await _enter(tester, 0, 'maple river 24');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Lock and upload'));
    await tester.pumpAndSettle();
    expect(
      find.text(onlineProblemText(OnlineProblem.samePassword)),
      findsOneWidget,
    );
    expect(account.calls, isNot(contains('startNewCopy')));

    await _enter(tester, 0, 'quiet lamp copper');
    await _enter(tester, 1, 'quiet lamp window');
    await tester.tap(find.text('Lock and upload'));
    await tester.pumpAndSettle();
    expect(find.text("These two don't match."), findsOneWidget);

    await _enter(tester, 1, 'quiet lamp copper');
    await tester.tap(find.text('Lock and upload'));
    await tester.pumpAndSettle();
    expect(account.calls, contains('startNewCopy'));
    expect(account.passphrase, 'quiet lamp copper');
    expect(find.text('Choose a passphrase'), findsNothing);
  });

  testWidgets('a copy that is already online is never replaced unasked', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.newAccount);
    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I've opened it"));
    await tester.pumpAndSettle();
    expect(find.text('Type your passphrase'), findsOneWidget);
    expect(find.text('Lock and upload'), findsNothing);
  });

  testWidgets('the same-as-password check only knows this sheet', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      found: OnlineFound.nothing,
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.newAccount);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'long login password');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I've opened it"));
    await tester.pumpAndSettle();

    await _enter(tester, 0, 'different words here');
    await _enter(tester, 1, 'different words here');
    await tester.tap(find.text('Lock and upload'));
    await tester.pumpAndSettle();
    expect(account.calls, contains('startNewCopy'));
  });

  testWidgets('Suggest one fills both fields and shows them', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.change);

    await tester.tap(find.text('Suggest one'));
    await tester.pumpAndSettle();

    final List<TextField> fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields, hasLength(2));
    expect(fields[0].controller!.text.split(' '), hasLength(5));
    expect(fields[0].controller!.text, fields[1].controller!.text);
    expect(fields[0].obscureText, isFalse);
    expect(fields[1].obscureText, isFalse);
    expect(find.text('Hide'), findsOneWidget);
  });

  testWidgets('waiting only blocks the button and says One moment', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    account.gate = Completer<void>();
    await _open(tester, env, account, OnlineStart.newAccount);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('One moment…'), findsOneWidget);
    final TextField email = tester.widget<TextField>(
      find.byType(TextField).at(0),
    );
    expect(email.enabled, isNot(false));
    await _enter(tester, 0, 'other@example.com');
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      'other@example.com',
    );
    expect(find.bySemanticsLabel('Close'), findsWidgets);

    account.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('an existing login unlocks or joins the copy', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(unlockResult: false);
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.existing);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Type your passphrase'), findsOneWidget);

    await _enter(tester, 0, 'quiet lamp copper');
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('I found your online copy'), findsOneWidget);
    expect(
      find.text(
        "Together keeps what's here and adds what's online. If something is "
        'in both, the latest one wins.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Put both together'));
    await tester.pumpAndSettle();
    expect(account.joinedReplace, isFalse);
    expect(find.text('I found your online copy'), findsNothing);
  });

  testWidgets('replacing needs a second tap', (WidgetTester tester) async {
    final Env env = Env();
    addTearDown(env.close);
    final DateTime synced = env.ctx.now().subtract(const Duration(days: 1));
    final FakeOnlineAccount account = FakeOnlineAccount(
      unlockResult: false,
      copySynced: synced,
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.existing);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await _enter(tester, 0, 'quiet lamp copper');
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();

    expect(find.text(onlineJoinSub(synced, env.ctx.now())), findsOneWidget);
    await tester.tap(find.text("Replace what's on this phone"));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "This removes the tasks, habits, meals and money on this phone now. "
        "You can't undo it.",
      ),
      findsOneWidget,
    );
    expect(account.calls, isNot(contains('join')));
    await tester.tap(find.text("Yes, replace what's here"));
    await tester.pumpAndSettle();
    expect(account.joinedReplace, isTrue);
  });

  testWidgets('forgotten passphrase starts again from a new one', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.existing);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot your passphrase?'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        "Without that phone, the online copy can't be opened",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete it and start again'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a passphrase'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('changing the passphrase needs internet', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.waiting),
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.change);

    expect(find.text('Set a new passphrase'), findsOneWidget);
    expect(find.textContaining('Every browser is signed out.'), findsOneWidget);
    await _enter(tester, 0, 'quiet lamp copper');
    await _enter(tester, 1, 'quiet lamp copper');
    await tester.ensureVisible(find.text('Save passphrase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save passphrase'));
    await tester.pumpAndSettle();
    expect(
      find.text('You need internet to set a new passphrase.'),
      findsOneWidget,
    );
    expect(account.calls, isNot(contains('changePassphrase')));

    account.emit(const OnlineState(stage: OnlineStage.synced));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save passphrase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save passphrase'));
    await tester.pumpAndSettle();
    expect(account.calls, contains('changePassphrase'));
    expect(account.passphrase, 'quiet lamp copper');
  });

  testWidgets('closing the sheet drops everything typed', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      found: OnlineFound.nothing,
    );
    addTearDown(account.close);
    await _open(tester, env, account, OnlineStart.newAccount);

    await _enter(tester, 0, 'me@example.com');
    await _enter(tester, 1, 'maple river 24');
    await tester.tap(find.bySemanticsLabel('Close').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      isEmpty,
    );
  });

  testWidgets(
    'the sheet fits at 200% text with the keyboard open in three looks',
    (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final FakeOnlineAccount account = FakeOnlineAccount(unlockResult: false);
      addTearDown(account.close);

      final List<(Brightness, AuroraLook)> looks = <(Brightness, AuroraLook)>[
        (Brightness.light, AuroraLook.aurora),
        (Brightness.dark, AuroraLook.aurora),
        (Brightness.light, AuroraLook.plum),
      ];
      for (final (Brightness brightness, AuroraLook look) in looks) {
        for (final OnlineStart start in OnlineStart.values) {
          account.emit(
            start == OnlineStart.change
                ? const OnlineState(stage: OnlineStage.synced)
                : const OnlineState(),
          );
          await _open(
            tester,
            env,
            account,
            start,
            brightness: brightness,
            look: look,
            textScale: 2,
            keyboard: 280,
          );
          expect(tester.takeException(), isNull, reason: start.name);
          await tester.tap(find.bySemanticsLabel('Close').last);
          await tester.pumpAndSettle();
        }
      }
    },
  );
}
