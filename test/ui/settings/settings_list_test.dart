import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/updates/updates.dart';
import 'package:aurora/ui/settings/settings_icons.dart';
import 'package:aurora/ui/settings/settings_list.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_providers.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

class _RemindersPort extends UnavailableRemindersPort {
  _RemindersPort(this.access);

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

  @override
  Future<bool?> exactAlarmsAllowed() async => true;
}

class _UpdatesPort extends UnavailableUpdatesPort {
  _UpdatesPort({this.version = '0.1.9', this.checked, this.state});

  final String version;
  final DateTime? checked;
  final UpdateState? state;

  @override
  String get currentVersion => version;

  @override
  DateTime? get lastCheckedAt => checked;

  @override
  Stream<UpdateState> watchState() => Stream<UpdateState>.value(
    state ?? UpdateIdle(currentVersion: version, lastCheckedAt: checked),
  );
}

UpdateInfo _info(String version) => UpdateInfo(
  version: Version.tryParse(version)!,
  versionName: version,
  apkUrl: 'https://example.invalid/app.apk',
  sha256Url: 'https://example.invalid/app.apk.sha256',
  notes: '',
);

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  UpdatesPort? updatesPort,
  RemindersPort? remindersPort,
  Future<NotificationAccess?> Function()? notificationAccess,
  int? analyticsTotal,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (updatesPort != null)
        updatesPortProvider.overrideWithValue(updatesPort),
      if (remindersPort != null)
        remindersPortProvider.overrideWithValue(remindersPort),
      if (notificationAccess != null)
        notificationAccessProvider.overrideWith(
          (Ref ref) => notificationAccess(),
        ),
      if (analyticsTotal != null)
        analyticsTotalProvider.overrideWith(
          (ref) => Stream<int>.value(analyticsTotal),
        ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _pumpList(
  WidgetTester tester,
  Env env, {
  Size size = const Size(390, 1500),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  UpdatesPort? updatesPort,
  RemindersPort? remindersPort,
  Future<NotificationAccess?> Function()? notificationAccess,
  int? analyticsTotal,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      const SettingsPage(),
      brightness: brightness,
      textScale: textScale,
      updatesPort: updatesPort,
      remindersPort: remindersPort,
      notificationAccess: notificationAccess,
      analyticsTotal: analyticsTotal,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Settings icons', () {
    test('all 13 icons parse and sit inside the 20 by 20 grid', () {
      expect(settingsIconPaths.keys.toSet(), settingsPaneTitles.keys.toSet());
      for (final MapEntry<String, String> e in settingsIconPaths.entries) {
        final Rect bounds = parseSvgPath(e.value).getBounds();
        expect(bounds.isEmpty, isFalse, reason: e.key);
        expect(bounds.left, greaterThanOrEqualTo(0), reason: e.key);
        expect(bounds.top, greaterThanOrEqualTo(0), reason: e.key);
        expect(bounds.right, lessThanOrEqualTo(20), reason: e.key);
        expect(bounds.bottom, lessThanOrEqualTo(20), reason: e.key);
        expect(bounds.width, greaterThan(4), reason: e.key);
        expect(bounds.height, greaterThan(4), reason: e.key);
      }
    });

    test('arc flags that run into the next number stay separate', () {
      final Rect bounds = parseSvgPath(
        'M10 2.5a7.5 7.5 0 100 15 7.5 7.5 0 000-15',
      ).getBounds();
      expect(bounds.left, closeTo(2.5, 0.1));
      expect(bounds.top, closeTo(2.5, 0.1));
      expect(bounds.right, closeTo(17.5, 0.1));
      expect(bounds.bottom, closeTo(17.5, 0.1));
    });

    test('an unsupported command is rejected', () {
      expect(() => parseSvgPath('M0 0Q1 1 2 2'), throwsFormatException);
    });
  });

  testWidgets('four named groups hold every page in the design order', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pumpList(tester, env);

    for (final SettingsSection section in settingsSections) {
      expect(find.text(section.title), findsOneWidget, reason: section.title);
      final Finder heading = find.ancestor(
        of: find.text(section.title),
        matching: find.byWidgetPredicate(
          (Widget w) => w is Semantics && w.properties.header == true,
        ),
      );
      expect(heading, findsOneWidget, reason: '${section.title} is a header');
    }

    final List<String> order = <String>[
      for (final SettingsSection section in settingsSections)
        for (final String id in section.paneIds)
          if (id != 'web') settingsPaneTitles[id]!,
    ];
    expect(order.length, 13);
    double previousTop = -1;
    for (final String title in order) {
      final double top = tester.getTopLeft(find.text(title)).dy;
      expect(top, greaterThan(previousTop), reason: title);
      previousTop = top;
    }

    // Each heading sits above its first row and below the one before it.
    for (final SettingsSection section in settingsSections) {
      final double headingTop = tester.getTopLeft(find.text(section.title)).dy;
      final double firstRowTop = tester
          .getTopLeft(find.text(settingsPaneTitles[section.paneIds.first]!))
          .dy;
      expect(firstRowTop, greaterThan(headingTop), reason: section.title);
    }

    expect(
      tester.getSize(find.byType(SettingsPaneRow).first).height,
      greaterThanOrEqualTo(53),
    );
    final Text heading = tester.widget<Text>(find.text('You'));
    expect(heading.style?.fontSize, 15);
    expect(heading.style?.fontWeight, FontWeight.w600);
    expect(heading.style?.color, AuroraColors.light.mute);

    final Text title = tester.widget<Text>(find.text('Daily goals'));
    expect(title.style?.fontSize, 16);
    expect(title.style?.fontWeight, FontWeight.w600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the default subtitles read as the design says', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await env.tasks.createTask(title: 'Take vitamins', day: '2026-12-24');
    await env.habits.createHabit(name: 'Read', kind: 'check');
    await env.memory.add(text: 'You like tea', topic: MemoryTopics.food);
    await env.groups.createGroup(name: 'Study', color: kGroupColors.first.$2);
    await env.settings.setString(SettingKeys.theme, 'light');
    await env.settings.setString(SettingKeys.colourLook, 'plum');
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    await env.settings.setBool(SettingKeys.quietHours, false);
    await env.settings.setBool(SettingKeys.trackChanges, false);
    await _pumpList(
      tester,
      env,
      updatesPort: _UpdatesPort(
        checked: DateTime(2026, 12, 24, 7),
        state: UpdateIdle(
          currentVersion: '0.1.9',
          lastCheckedAt: DateTime(2026, 12, 24, 7),
        ),
      ),
    );

    expect(find.text('Not connected'), findsOneWidget);
    expect(find.text('Add one to use your own AI'), findsOneWidget);
    expect(find.text('2,100 kcal, 120 g protein'), findsOneWidget);
    expect(find.text('Rs 35,000 a month'), findsOneWidget);
    expect(find.text('Plum colours, light'), findsOneWidget);
    expect(find.text('All on'), findsOneWidget);
    expect(find.text('No changes yet'), findsNothing);
    expect(find.text('Not tracking'), findsOneWidget);
    expect(find.text('Asks before adding'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('1 thing about you'), findsOneWidget);
    expect(find.text('1 task, 1 habit'), findsOneWidget);
    expect(find.text('No quiet hours'), findsOneWidget);
    expect(find.text('Version 0.1.9, checked today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty memory, no changes and one change subtitles', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pumpList(tester, env, analyticsTotal: 0);
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(find.text('No changes yet'), findsOneWidget);
    expect(find.text('Quiet 10:00 pm to 7:00 am'), findsOneWidget);
    expect(find.text('Aurora colours, match phone'), findsOneWidget);

    await _pumpList(tester, env, analyticsTotal: 1);
    expect(find.text('1 change in the last 7 days'), findsOneWidget);

    await _pumpList(tester, env, analyticsTotal: 3);
    expect(find.text('3 changes in the last 7 days'), findsOneWidget);
  });

  testWidgets('updates show checked days and available or ready', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final DateTime now = env.clock.now;

    await _pumpList(tester, env, updatesPort: _UpdatesPort(version: '0.1.9'));
    expect(find.text('Version 0.1.9'), findsOneWidget);

    await _pumpList(
      tester,
      env,
      updatesPort: _UpdatesPort(checked: now.subtract(const Duration(days: 1))),
    );
    expect(find.text('Version 0.1.9, checked yesterday'), findsOneWidget);

    await _pumpList(
      tester,
      env,
      updatesPort: _UpdatesPort(checked: now.subtract(const Duration(days: 3))),
    );
    expect(find.text('Version 0.1.9, checked 3 days ago'), findsOneWidget);

    await _pumpList(
      tester,
      env,
      updatesPort: _UpdatesPort(
        state: UpdateFound(info: _info('0.1.10'), currentVersion: '0.1.9'),
      ),
    );
    final Finder available = find.text('Update available, 0.1.10');
    expect(available, findsOneWidget);
    final Text text = tester.widget<Text>(available);
    expect(text.style?.color, AuroraColors.light.link);
    expect(text.style?.fontWeight, FontWeight.w600);

    await _pumpList(
      tester,
      env,
      updatesPort: _UpdatesPort(
        state: UpdateReadyToInstall(
          info: _info('0.1.10'),
          filePath: '/tmp/app.apk',
        ),
      ),
    );
    expect(find.text('Update available, 0.1.10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications off marks the row and carries its words', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _RemindersPort port = _RemindersPort(NotificationAccess.denied);
    Future<NotificationAccess?> readAccess() async =>
        port.access == NotificationAccess.unknown ? null : port.access;
    await _pumpList(
      tester,
      env,
      remindersPort: port,
      notificationAccess: readAccess,
    );

    final Finder off = find.text('Notifications are off');
    expect(off, findsOneWidget);
    expect(find.text('Quiet 10:00 pm to 7:00 am'), findsNothing);
    final Text text = tester.widget<Text>(off);
    expect(text.style?.color, AuroraColors.light.red);
    expect(text.style?.fontWeight, FontWeight.w600);
    expect(
      find.bySemanticsLabel('Reminders, Notifications are off'),
      findsOneWidget,
    );

    // An unreadable answer shows nothing rather than a wrong warning.
    await _pumpList(tester, env, notificationAccess: () async => null);
    expect(find.text('Notifications are off'), findsNothing);
    expect(find.text('Quiet 10:00 pm to 7:00 am'), findsOneWidget);
  });

  testWidgets('Reminders Allow asks for permission, then hides the row', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _RemindersPort port = _RemindersPort(NotificationAccess.denied);
    Future<NotificationAccess?> readAccess() async =>
        port.access == NotificationAccess.unknown ? null : port.access;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        env,
        const SettingsPage(initialPane: 'reminders'),
        remindersPort: port,
        notificationAccess: readAccess,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text("I can't ring until your phone allows it"),
      findsOneWidget,
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(port.asked, 1);
    expect(port.opened, 0);
    expect(find.text('Notifications are off'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Reminders Allow opens system settings when Android stops asking',
    (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final _RemindersPort port = _RemindersPort(
        NotificationAccess.permanentlyDenied,
      );
      Future<NotificationAccess?> readAccess() async =>
          port.access == NotificationAccess.unknown ? null : port.access;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          env,
          const SettingsPage(initialPane: 'reminders'),
          remindersPort: port,
          notificationAccess: readAccess,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(port.asked, 0);
      expect(port.opened, 1);

      // Turned on over there: coming back removes the row.
      port.access = NotificationAccess.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Notifications are off'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the whole name card focuses the field and saves on leaving', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(env, const SettingsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('What I call you'));
    await tester.pump();
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode?.hasFocus, isTrue);

    await tester.enterText(find.byType(TextField), 'Maya');
    await tester.pump(const Duration(milliseconds: 100));
    expect(await env.settings.getString(SettingKeys.userName), isNot('Maya'));

    // Leaving before the 500 ms timer fires still saves the name.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.userName), 'Maya');
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets(
      'the grouped list fits 360 wide at 200% text in ${brightness.name}',
      (WidgetTester tester) async {
        final Env env = Env();
        addTearDown(env.close);
        await _pumpList(
          tester,
          env,
          size: const Size(360, 780),
          brightness: brightness,
          textScale: 2,
        );
        final Finder list = find.byType(ListView);
        for (int step = 0; step < 12; step++) {
          await tester.drag(list, const Offset(0, -500));
          await tester.pump();
        }
        for (int step = 0; step < 12; step++) {
          await tester.drag(list, const Offset(0, 500));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final Text title = tester.widget<Text>(find.text('Daily goals'));
        expect(title.style?.fontSize, 16);
        expect(
          tester
              .widget<Text>(find.text('Quiet 10:00 pm to 7:00 am'))
              .style
              ?.color,
          brightness == Brightness.dark
              ? AuroraColors.dark.mute2
              : AuroraColors.light.mute2,
        );
      },
    );
  }

  testWidgets('the subtitle uses one line normally and two with large text', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pumpList(tester, env);
    expect(
      tester.widget<Text>(find.text('Quiet 10:00 pm to 7:00 am')).maxLines,
      1,
    );

    await _pumpList(tester, env, textScale: 1.3);
    expect(
      tester.widget<Text>(find.text('Quiet 10:00 pm to 7:00 am')).maxLines,
      2,
    );
  });
}
