import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart' show timersFailed;
import 'package:aurora/shell/ports/reminders_port.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/reminders_off_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/support.dart' show FakeGateway;

class _Port extends UnavailableRemindersPort {
  _Port(this.access);

  NotificationAccess access;
  int asked = 0;
  int opened = 0;

  @override
  Future<NotificationAccess> notificationAccess() async => access;

  @override
  Future<NotificationAccess> requestNotifications() async {
    asked++;
    return access = NotificationAccess.granted;
  }

  @override
  Future<bool> openSettings() async {
    opened++;
    return true;
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Albert Sans',
    )..addFont(rootBundle.load('assets/fonts/AlbertSans.ttf'))).load();
  });

  Future<void> pump(
    WidgetTester tester,
    _Port port, {
    bool dark = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [remindersPortProvider.overrideWithValue(port)],
        child: MaterialApp(
          theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Scaffold(
              body: ListView(children: const <Widget>[RemindersOffCard()]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('warns only when notifications are off', (tester) async {
    await pump(tester, _Port(NotificationAccess.granted));
    expect(find.text("Reminders can't ring"), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, _Port(NotificationAccess.unknown));
    expect(find.text("Reminders can't ring"), findsNothing);
  });

  testWidgets('warns when reminders could not be set', (tester) async {
    addTearDown(() => remindersFailed.value = false);
    await pump(tester, _Port(NotificationAccess.granted));
    remindersFailed.value = true;
    await tester.pump();
    expect(find.text("Reminders can't ring"), findsOneWidget);
    expect(find.text('Allow'), findsNothing);
    remindersFailed.value = false;
    await tester.pump();
    expect(find.text("Reminders can't ring"), findsNothing);
  });

  testWidgets('warns when timers could not be set', (tester) async {
    addTearDown(() => timersFailed.value = false);
    await pump(tester, _Port(NotificationAccess.granted));
    timersFailed.value = true;
    await tester.pump();
    expect(find.text("Timers can't ring"), findsOneWidget);
    timersFailed.value = false;
    await tester.pump();
    expect(find.text("Timers can't ring"), findsNothing);
  });

  testWidgets('Allow asks, and the card goes once they are on', (tester) async {
    final _Port port = _Port(NotificationAccess.denied);
    await pump(tester, port);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(port.asked, 1);
    expect(port.opened, 0);
    expect(find.text("Reminders can't ring"), findsNothing);
  });

  testWidgets('after two refusals Allow opens the system settings', (
    tester,
  ) async {
    final _Port port = _Port(NotificationAccess.permanentlyDenied);
    await pump(tester, port);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(port.asked, 0);
    expect(port.opened, 1);

    // Turned on over there: coming back removes the warning.
    port.access = NotificationAccess.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text("Reminders can't ring"), findsNothing);
  });

  for (final bool dark in <bool>[false, true]) {
    testWidgets('fits 320 wide with large text, dark: $dark', (tester) async {
      await pump(
        tester,
        _Port(NotificationAccess.denied),
        dark: dark,
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Allow'), findsOneWidget);
    });
  }

  test('the test reminder is a real alarm, one minute away', () async {
    final FakeGateway gateway = FakeGateway();
    final DateTime now = DateTime.utc(2026, 6, 15, 9);
    final bool ok = await AuroraRemindersPort(
      gateway: gateway,
      now: () => now,
    ).testReminder();
    expect(ok, isTrue);
    expect(gateway.shown, isEmpty);
    final AlarmRequest set = gateway.scheduled.single;
    expect(set.ringAtUtc, now.add(const Duration(minutes: 1)));
    expect(set.exact, isTrue);
  });
}
