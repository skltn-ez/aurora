import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/settings/online/online_text.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/helpers.dart';
import 'fake_online_account.dart';
import 'online_test_app.dart';

Future<void> _pump(
  WidgetTester tester,
  Env env,
  FakeOnlineAccount account, {
  Brightness brightness = Brightness.light,
  AuroraLook look = AuroraLook.aurora,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    onlineTestApp(
      env,
      account: account,
      home: const SettingsPage(initialPane: 'net'),
      brightness: brightness,
      look: look,
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _dragAll(WidgetTester tester) async {
  final Finder list = find.byType(ListView);
  for (int i = 0; i < 8; i++) {
    await tester.drag(list, const Offset(0, -500));
    await tester.pump();
  }
  for (int i = 0; i < 8; i++) {
    await tester.drag(list, const Offset(0, 500));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  test('the Settings row short state names every stage', () {
    expect(onlineStateLabel(const OnlineState()), 'Off');
    expect(
      onlineStateLabel(const OnlineState(copyKept: true)),
      'Off, online copy kept',
    );
    expect(
      onlineStateLabel(const OnlineState(stage: OnlineStage.synced)),
      'In sync',
    );
    expect(
      onlineStateLabel(const OnlineState(stage: OnlineStage.moving)),
      'Uploading',
    );
    expect(
      onlineStateLabel(
        const OnlineState(stage: OnlineStage.waiting, waiting: 3),
      ),
      '3 changes waiting',
    );
    expect(
      onlineStateLabel(
        const OnlineState(stage: OnlineStage.waiting, waiting: 1),
      ),
      '1 change waiting',
    );
    expect(
      onlineStateLabel(const OnlineState(stage: OnlineStage.failing)),
      "Couldn't sync",
    );
  });

  testWidgets('the row is absent without an account and sits in Phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(onlineTestApp(env, home: const SettingsPage()));
    await tester.pumpAndSettle();
    final Finder scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Your data'),
      200,
      scrollable: scrollable,
    );
    expect(find.text('Aurora online'), findsNothing);

    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);
    await tester.pumpWidget(
      onlineTestApp(env, account: account, home: const SettingsPage()),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Aurora online'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Aurora online'), findsOneWidget);
    expect(find.text('In sync'), findsOneWidget);
  });

  testWidgets('off shows what goes online and what stays here', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    await _pump(tester, env, account);

    expect(find.text('What goes online'), findsOneWidget);
    expect(find.text('What stays on this phone'), findsOneWidget);
    expect(find.text('Nothing has been uploaded.'), findsOneWidget);
    expect(find.byType(AuroraSwitch), findsOneWidget);
    expect(find.text('Passphrase'), findsNothing);
    expect(find.text('Delete the online copy'), findsNothing);
  });

  testWidgets('moving cards name all three moves and announce progress', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    await _pump(tester, env, account);

    final SemanticsHandle handle = tester.ensureSemantics();

    for (final (OnlineMove move, String head) in <(OnlineMove, String)>[
      (OnlineMove.firstUpload, 'Locking and uploading'),
      (OnlineMove.newPassphrase, 'Locking with your new passphrase'),
      (OnlineMove.joining, 'Getting your things'),
    ]) {
      account.emit(
        OnlineState(stage: OnlineStage.moving, move: move, progress: 0.62),
      );
      await tester.pumpAndSettle();
      expect(find.text(head), findsOneWidget);
      if (move == OnlineMove.newPassphrase) {
        expect(
          find.textContaining('Everything is locked again and uploaded.'),
          findsOneWidget,
        );
      } else {
        expect(find.textContaining('You can leave this page.'), findsOneWidget);
      }
      final SemanticsNode bar = tester.getSemantics(
        find.bySemanticsLabel('Uploading'),
      );
      expect(bar.value, '62%');
    }
    account.emit(
      const OnlineState(
        stage: OnlineStage.moving,
        move: OnlineMove.newPassphrase,
        progress: 0.4,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Browsers ask for the new passphrase'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('offline and failing cards use the right singular', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    await _pump(tester, env, account);

    account.emit(const OnlineState(stage: OnlineStage.waiting, waiting: 3));
    await tester.pumpAndSettle();
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text(
        "3 changes are waiting on this phone. They'll sync by themselves "
        "when you're back online.",
      ),
      findsOneWidget,
    );

    account.emit(const OnlineState(stage: OnlineStage.waiting, waiting: 1));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "1 change is waiting on this phone. It'll sync by itself when "
        "you're back online.",
      ),
      findsOneWidget,
    );

    account.emit(const OnlineState(stage: OnlineStage.failing, waiting: 1));
    await tester.pumpAndSettle();
    expect(find.text("I couldn't sync"), findsOneWidget);
    expect(
      find.text(
        "The online service didn't answer. 1 change is safe on this phone, "
        "and I'll keep trying.",
      ),
      findsOneWidget,
    );

    account.emit(const OnlineState(stage: OnlineStage.failing, waiting: 3));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "The online service didn't answer. 3 changes are safe on this phone, "
        "and I'll keep trying.",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(account.calls, contains('syncNow'));
  });

  testWidgets('signed out shows the peach card and opens sign in', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.signedOut),
    );
    addTearDown(account.close);
    await _pump(tester, env, account);

    expect(find.text("You're signed out"), findsOneWidget);
    expect(
      find.text('Your things are safe on this phone. Sign in to sync again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(
      find.text('You use this to sign in from a browser.'),
      findsOneWidget,
    );
  });

  testWidgets('synced pane shows address, devices and passphrase', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final DateTime now = env.ctx.now();
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: OnlineState(
        stage: OnlineStage.synced,
        lastSynced: now.subtract(const Duration(seconds: 20)),
      ),
      devices: <OnlineDevice>[
        OnlineDevice(
          id: 'c1',
          name: 'Chrome on Windows',
          seen: now.subtract(const Duration(minutes: 5)),
          browser: true,
          me: false,
        ),
        OnlineDevice(
          id: 's1',
          name: 'Safari on iPad',
          seen: now.subtract(const Duration(days: 1)),
          browser: true,
          me: false,
        ),
      ],
    );
    addTearDown(account.close);

    final List<MethodCall> clipboard = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          if (call.method == 'Clipboard.setData') clipboard.add(call);
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await _pump(tester, env, account);

    expect(find.textContaining('In sync'), findsOneWidget);
    expect(find.text('Open it in any browser'), findsOneWidget);
    expect(find.text('aurora.example.com'), findsOneWidget);
    expect(find.text('Used 5 minutes ago'), findsOneWidget);
    expect(
      find.text(onlineDeviceSeen(now.subtract(const Duration(days: 1)), now)),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Sign out Chrome on Windows'), findsOneWidget);
    expect(find.text('Passphrase'), findsOneWidget);
    expect(find.text('Sign out all'), findsOneWidget);

    await tester.ensureVisible(
      find.bySemanticsLabel('Sign out Chrome on Windows'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Sign out Chrome on Windows'));
    await tester.pumpAndSettle();
    expect(account.signedOutId, 'c1');
    expect(find.text('Chrome on Windows'), findsNothing);

    await tester.ensureVisible(find.text('Copy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(clipboard, hasLength(1));
    expect(clipboard.first.arguments, <String, Object?>{
      'text': 'aurora.example.com',
    });
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('Sign out all clears every browser', (WidgetTester tester) async {
    final Env env = Env();
    addTearDown(env.close);
    final DateTime now = env.ctx.now();
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
      devices: <OnlineDevice>[
        OnlineDevice(
          id: 'c1',
          name: 'Chrome on Windows',
          seen: now.subtract(const Duration(minutes: 5)),
          browser: true,
          me: false,
        ),
        OnlineDevice(
          id: 's1',
          name: 'Safari on iPad',
          seen: now.subtract(const Duration(days: 1)),
          browser: true,
          me: false,
        ),
      ],
    );
    addTearDown(account.close);
    await _pump(tester, env, account);

    await tester.ensureVisible(find.text('Sign out all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out all'));
    await tester.pumpAndSettle();
    expect(account.signedOutId, isNull);
    expect(find.text('Signed out everywhere else'), findsOneWidget);
    expect(find.text('None right now.'), findsOneWidget);
  });

  testWidgets('passphrase change and delete open their sheets', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);
    await _pump(tester, env, account);

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Set a new passphrase'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete the online copy'));
    await tester.pumpAndSettle();
    expect(find.text('Delete the online copy?'), findsOneWidget);
    await tester.tap(find.text('Delete the online copy').last);
    await tester.pumpAndSettle();
    expect(account.turnedOffDelete, isTrue);
  });

  testWidgets('turning off keeps the copy or deletes it', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);
    await _pump(tester, env, account);

    await tester.tap(find.byType(AuroraSwitch));
    await tester.pumpAndSettle();
    expect(find.text('Turn off Aurora online?'), findsOneWidget);
    expect(find.text('Leave it on'), findsOneWidget);
    await tester.tap(find.text('Turn off, keep the online copy'));
    await tester.pumpAndSettle();
    expect(account.turnedOffDelete, isFalse);
  });

  testWidgets('off with a kept copy offers deleting it', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(copyKept: true),
    );
    addTearDown(account.close);
    await _pump(tester, env, account);

    expect(
      find.text(
        'Your online copy is still there, and still locked. Turn this on '
        'to use it again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Delete the online copy'), findsOneWidget);
    expect(find.text('Off, online copy kept'), findsNothing);
  });

  testWidgets('a sign-out that failed is shown and can be tried again', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(signOut: OnlineSignOut.waiting),
    );
    addTearDown(account.close);
    await _pump(tester, env, account);
    expect(find.text('Your browsers may still be signed in'), findsOneWidget);
    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    expect(account.calls, contains('retrySignOut'));

    account.emit(const OnlineState(signOut: OnlineSignOut.needsLogin));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sign in here'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);

    account.emit(const OnlineState());
    await tester.pumpAndSettle();
    expect(find.text('Your browsers may still be signed in'), findsNothing);
  });

  testWidgets(
    'every state fits at 200% text on a narrow screen in three looks',
    (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final FakeOnlineAccount account = FakeOnlineAccount();
      addTearDown(account.close);

      final List<OnlineState> states = <OnlineState>[
        const OnlineState(),
        const OnlineState(signOut: OnlineSignOut.waiting),
        const OnlineState(signOut: OnlineSignOut.needsLogin),
        const OnlineState(stage: OnlineStage.moving, move: OnlineMove.joining),
        const OnlineState(stage: OnlineStage.waiting, waiting: 3),
        const OnlineState(stage: OnlineStage.failing, waiting: 1),
        const OnlineState(stage: OnlineStage.signedOut),
        OnlineState(stage: OnlineStage.synced, lastSynced: env.ctx.now()),
      ];
      final List<(Brightness, AuroraLook)> looks = <(Brightness, AuroraLook)>[
        (Brightness.light, AuroraLook.aurora),
        (Brightness.dark, AuroraLook.aurora),
        (Brightness.light, AuroraLook.plum),
      ];

      for (final (Brightness brightness, AuroraLook look) in looks) {
        for (final OnlineState state in states) {
          account.emit(state);
          await tester.pumpWidget(
            onlineTestApp(
              env,
              account: account,
              home: const SettingsPage(initialPane: 'net'),
              brightness: brightness,
              look: look,
              textScale: 2,
            ),
          );
          await tester.pumpAndSettle();
          await _dragAll(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: '${state.stage.name} in ${brightness.name} ${look.name}',
          );
        }
      }
    },
  );
}
