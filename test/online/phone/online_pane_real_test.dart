import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:aurora/ui/settings/online/online_pane.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../../ui/settings/online/online_test_app.dart';
import 'phone_helpers.dart';

Future<void> _settleWork(WidgetTester tester) async {
  for (int i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets(
    'the real pane shows the account in sync and turns off keeping the copy',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final PhoneWorld world = PhoneWorld();
      addTearDown(world.close);
      final PhoneOnlineAccount account = world.account();
      await tester.runAsync(() async {
        await account.start();
        await account.createLogin('sam@example.com', 'correct horse');
        world.server.confirm('sam@example.com');
        await account.signIn('sam@example.com', 'correct horse');
        await account.startNewCopy('a long passphrase');
        await waitUntil(
          () => account.state.stage == OnlineStage.synced,
          reason: 'first upload',
        );
        account.pause();
      });

      final Env env = Env();
      addTearDown(env.close);
      await tester.pumpWidget(
        onlineTestApp(
          env,
          account: account,
          home: const SingleChildScrollView(child: OnlinePane()),
        ),
      );
      await _settleWork(tester);
      expect(find.text('Aurora online'), findsOneWidget);
      expect(find.textContaining('In sync'), findsWidgets);
      expect(find.byType(AuroraSwitch), findsOneWidget);

      await tester.tap(find.byType(AuroraSwitch));
      await tester.pumpAndSettle();
      expect(find.text('Turn off Aurora online?'), findsOneWidget);
      await tester.tap(find.text('Turn off, keep the online copy'));
      await _settleWork(tester);
      expect(account.state.stage, OnlineStage.off);
      expect(account.state.copyKept, isTrue);
      expect(find.text('Delete the online copy'), findsOneWidget);
      expect(
        find.text(
          'Your online copy is still there, and still locked. Turn this '
          'on to use it again.',
        ),
        findsOneWidget,
      );
    },
  );
}
