import 'package:aurora/app_providers.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/shell/ports/calendars_port.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../../platform/calendar/helpers.dart';

/// The phone's permission, which a test can refuse or take away.
class _Perm implements CalendarPermissionSource {
  String state = 'granted';
  String answer = 'granted';
  int settingsOpened = 0;

  @override
  Future<String> current() async => state;

  @override
  Future<String> request() async {
    state = answer;
    return answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

NativeCalendar _google(
  String id, {
  String name = 'Calendar',
  bool primary = false,
  bool writable = true,
  bool visible = true,
}) => NativeCalendar(
  id: id,
  accountName: 'me@example.com',
  accountType: 'com.google',
  displayName: name,
  color: null,
  writable: writable,
  primary: primary,
  visible: visible,
);

void main() {
  late Env env;
  late FakeCalendarNative native;
  late _Perm perm;
  late AuroraCalendarsPort port;

  void buildPort() {
    port = AuroraCalendarsPort(
      db: env.db,
      ctx: env.ctx,
      sync: syncOf(env, native),
      permissions: CalendarPermissions(perm),
    );
  }

  setUp(() {
    env = Env();
    perm = _Perm();
    native = FakeCalendarNative([
      _google('1', name: 'Work', primary: true),
      _google('2', name: 'Holidays', writable: false),
      _google('3', name: 'Gym', visible: false),
    ]);
    buildPort();
  });

  tearDown(() => env.close());

  /// [writesOn] overrides the calendar-writing switch. It is on here so these
  /// tests keep checking the writing choices, which the app hides for now.
  Widget app({required bool dark, double textScale = 1, bool writesOn = true}) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        calendarsPortProvider.overrideWithValue(port),
        calendarWritesEnabledProvider.overrideWithValue(writesOn),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: SettingsPage(initialPane: 'cal')),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> pumpPane(
    WidgetTester tester, {
    bool dark = false,
    double textScale = 1,
    double height = 844,
    bool writesOn = true,
  }) async {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(dark: dark, textScale: textScale, writesOn: writesOn),
    );
    await settle(tester);
  }

  /// Ages past the toast so no SnackBar timer is pending when the test ends.
  Future<void> toastGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  Future<void> seedConnected() =>
      port.connect('google', way: 'both', selected: {'1', '2'});

  for (final bool dark in <bool>[false, true]) {
    final String mode = dark ? 'dark' : 'light';

    testWidgets('empty pane offers to connect each provider ($mode)', (
      tester,
    ) async {
      await pumpPane(tester, dark: dark);

      expect(find.text('Not connected'), findsNWidgets(3));
      expect(
        find.text('Connect one to see your events next to your tasks.'),
        findsOneWidget,
      );
      expect(find.text('Sync now'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('connected pane lists the real calendars ($mode)', (
      tester,
    ) async {
      await tester.runAsync(seedConnected);
      await pumpPane(tester, dark: dark);

      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Work'), findsWidgets);
      expect(find.text('Holidays'), findsOneWidget);
      expect(find.text('Gym'), findsOneWidget);
      expect(find.text('New events go to'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
      expect(find.textContaining('hidden on the phone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('connected pane stays usable at 200% text', (tester) async {
    await tester.runAsync(seedConnected);
    await pumpPane(tester, textScale: 2);

    expect(find.text('Work'), findsWidgets);
    expect(find.text('Sync now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty pane stays usable at 200% text', (tester) async {
    await pumpPane(tester, textScale: 2, dark: true);

    expect(find.text('Not connected'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('refused access says so in a line and offers Open settings', (
    tester,
  ) async {
    perm.answer = 'denied';
    await pumpPane(tester);

    await tester.tap(find.text('Connect').first);
    await settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Allow access'));
    await settle(tester);

    expect(
      find.textContaining('Aurora needs calendar access to show your events'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Open settings'));
    await settle(tester);
    expect(perm.settingsOpened, 1);
    expect(await tester.runAsync(() => port.watchConnected().first), isEmpty);
  });

  testWidgets(
    'a Google account missing says to add one, and stays not connected',
    (tester) async {
      native.calendars.removeWhere((c) => c.accountType == 'com.google');
      await pumpPane(tester);

      await tester.tap(find.text('Connect').first);
      await settle(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AuroraPillButton, 'Allow access'));
      await settle(tester);

      expect(
        find.text("Add your Google account in the phone's settings first."),
        findsOneWidget,
      );
      expect(await tester.runAsync(() => port.watchConnected().first), isEmpty);
    },
  );

  testWidgets('connecting lists the calendars, shows the home, then connects', (
    tester,
  ) async {
    await pumpPane(tester);

    await tester.tap(find.text('Connect').first);
    await settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Allow access'));
    await settle(tester);

    expect(find.text('Calendars'), findsOneWidget);
    expect(find.text('Work'), findsWidgets);
    expect(find.text('New events go to'), findsOneWidget);
    expect(find.textContaining('hidden on the phone'), findsOneWidget);

    await tester.ensureVisible(
      find.widgetWithText(AuroraPillButton, 'Connect'),
    );
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Connect'));
    await settle(tester);
    await toastGone(tester);

    final CalendarPaneState s = await tester.runAsync(
      () => port.watchPane().first,
    ) as CalendarPaneState;
    expect(s.connected, ['google']);
    expect(
      s.home,
      '1',
      reason: 'the primary calendar is home before the first write',
    );
    expect(s.selected, {'1', '2'}, reason: 'the hidden calendar starts off');
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('writing off hides the writing choices and says it only reads', (
    tester,
  ) async {
    await tester.runAsync(seedConnected);
    await pumpPane(tester, writesOn: false);

    expect(find.text('Both ways'), findsNothing);
    expect(find.text('Only show my events'), findsNothing);
    expect(find.text('Sync between calendars'), findsNothing);
    expect(find.text('New events go to'), findsNothing);
    expect(find.text(calendarReadOnlyNote), findsOneWidget);
    // The calendars and the rest of the pane are still there.
    expect(find.text('Work'), findsWidgets);
    expect(find.text('Sync now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'connect sheet with writing off shows the note, not the choices',
    (tester) async {
      await pumpPane(tester, writesOn: false);

      await tester.tap(find.text('Connect').first);
      await settle(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AuroraPillButton, 'Allow access'));
      await settle(tester);

      expect(find.text('Calendars'), findsOneWidget);
      expect(find.text('Both ways'), findsNothing);
      expect(find.text('New events go to'), findsNothing);
      expect(find.text(calendarReadOnlyNote), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a failed sync says so, with the time of the last good one', (
    tester,
  ) async {
    await tester.runAsync(seedConnected);
    await tester.runAsync(
      () => env.tasks.createTask(
        title: 'Call mom',
        day: '2025-12-23',
        timeMinutes: 600,
      ),
    );
    native.failOnWrite = native.writeCalls + 1;

    // Tall enough that Sync now, the last row, is on screen to tap.
    await pumpPane(tester, height: 1400);

    await tester.tap(find.text('Sync now'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Sync failed. Last good sync'), findsOneWidget);
    await toastGone(tester);
  });
}
