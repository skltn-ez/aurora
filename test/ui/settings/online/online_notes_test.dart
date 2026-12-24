import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/settings/erase_sheet.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/helpers.dart';
import 'fake_online_account.dart';
import 'online_test_app.dart';

class _DeletingPort extends UnavailableDataPort {
  bool deleted = false;

  @override
  bool get isAvailable => true;

  @override
  Future<bool> deleteEverything() async {
    deleted = true;
    return true;
  }
}

void main() {
  testWidgets('the memory note adds the online copy only while it is on', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setBool(SettingKeys.useMemory, true);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);

    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      onlineTestApp(
        env,
        account: account,
        home: const SettingsPage(initialPane: 'mem'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Memories are kept on this phone'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining(
        'Memories are kept on this phone and, locked, in your online copy.',
      ),
      findsOneWidget,
    );

    account.emit(const OnlineState());
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Memories are kept on this phone. When you ask'),
      findsOneWidget,
    );
  });

  testWidgets('Delete everything says the online copy goes too', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
    );
    addTearDown(account.close);
    final _DeletingPort port = _DeletingPort();

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      onlineTestApp(
        env,
        account: account,
        home: Builder(
          builder: (BuildContext context) => Center(
            child: TextButton(
              onPressed: () => showEraseSheet(context, port: port),
              child: const Text('Erase'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erase'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Events stay in your calendars. Your online copy is deleted too.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete everything'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.tap(find.text('Delete everything').last);
    await tester.pumpAndSettle();
    expect(port.deleted, isTrue);
    expect(account.turnedOffDelete, isTrue);
    expect(account.calls, containsAllInOrder(<String>['turnOff', 'forget']));
  });

  testWidgets('nothing is deleted when the online copy cannot be', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final FakeOnlineAccount account = FakeOnlineAccount(
      state: const OnlineState(stage: OnlineStage.synced),
      turnOffError: const OnlineException(OnlineProblem.offline),
    );
    addTearDown(account.close);
    final _DeletingPort port = _DeletingPort();

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      onlineTestApp(
        env,
        account: account,
        home: Builder(
          builder: (BuildContext context) => Center(
            child: TextButton(
              onPressed: () => showEraseSheet(context, port: port),
              child: const Text('Erase'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erase'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Events stay in your calendars. Your online copy is deleted too.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete everything'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.tap(find.text('Delete everything').last);
    await tester.pumpAndSettle();
    expect(port.deleted, isFalse);
    expect(find.textContaining('so nothing was deleted'), findsOneWidget);
  });
}
