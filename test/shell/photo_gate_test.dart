import 'dart:async';

import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const String _title = "I can't read photos yet";
const String _foodSub =
    'Reading a photo needs an AI service. Add a key for one, or tell me what '
    "you ate and I'll count what I know.";
const String _moneySub =
    'Reading a receipt needs an AI service. Add a key for one, or type the '
    'expense in.';

/// Keys whose saved-key read waits until [gate] is completed, to hold a tap
/// in its check.
class _SlowKeys extends MemoryKeys {
  final Completer<void> gate = Completer<void>();

  @override
  Future<Map<String, String>> savedKeys() async {
    await gate.future;
    return super.savedKeys();
  }
}

Future<void> _mount(WidgetTester tester, Env data, {MemoryKeys? keys}) async {
  await tester.runAsync(
    () => data.settings.setBool(ShellKeys.welcomeDone, true),
  );
  final env = buildShellEnv(data, keys: keys);
  await tester.pumpWidget(
    AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
  );
  await flush(tester);
}

void _teardown(WidgetTester tester, Env data) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => data.close());
  });
}

Future<void> _agent(WidgetTester tester, Env data, String agent) =>
    tester.runAsync(() => data.settings.setString('preferredAgent', agent));

Future<void> _tapCamera(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.photo_camera_outlined).first);
  await flush(tester);
}

void _expectFoodSheet() {
  expect(find.text(_title), findsOneWidget);
  expect(find.text(_foodSub), findsOneWidget);
  expect(find.text('Add a key'), findsOneWidget);
  expect(find.text('Say what you ate'), findsOneWidget);
}

void main() {
  testWidgets('no reader: Today camera shows the food sheet and Add a key', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    // Built in calls nobody, even with a saved key waiting in storage.
    final MemoryKeys keys = MemoryKeys()..saved['claude'] = 'k3y4';
    await _mount(tester, data, keys: keys);

    await _tapCamera(tester);

    _expectFoodSheet();
    expect(find.byType(PhotoPage), findsNothing);

    await tester.tap(find.text('Add a key'));
    await flush(tester);

    expect(find.text(_title), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Your own keys'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no reader: Say what you ate opens Talk', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mount(tester, data);

    await _tapCamera(tester);
    _expectFoodSheet();

    await tester.tap(find.text('Say what you ate'));
    await flush(tester);

    expect(find.text(_title), findsNothing);
    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.byType(PhotoPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no reader: Food Photograph lunch offers Talk', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mount(tester, data);

    await tester.tap(find.text('Food').first);
    await flush(tester);
    final Finder photo = find.text('Photograph lunch');
    await tester.ensureVisible(photo);
    await tester.pump();
    await tester.tap(photo);
    await flush(tester);

    _expectFoodSheet();
    expect(find.byType(PhotoPage), findsNothing);

    await tester.tap(find.text('Say what you ate'));
    await flush(tester);

    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('no reader: Talk camera does not stack a second Talk page', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mount(tester, data);
    tester.widget<TodayPage>(find.byType(TodayPage)).onOpenTalk!();
    await flush(tester);
    expect(find.byType(TalkPage, skipOffstage: false), findsOneWidget);

    await _tapCamera(tester);
    _expectFoodSheet();
    expect(find.byType(PhotoPage), findsNothing);

    await tester.tap(find.text('Say what you ate'));
    await flush(tester);

    expect(find.text(_title), findsNothing);
    expect(find.byType(TalkPage, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no reader: Money Scan a receipt offers Type it in', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mount(tester, data);

    await tester.tap(find.text('Money').first);
    await flush(tester);
    final Finder scan = find.text('Scan a receipt');
    await tester.ensureVisible(scan);
    await tester.pump();
    await tester.tap(scan);
    await flush(tester);

    expect(find.text(_title), findsOneWidget);
    expect(find.text(_moneySub), findsOneWidget);
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Add a key'), findsOneWidget);
    expect(find.text('Say what you ate'), findsNothing);
    expect(find.byType(AuroraBottomSheet), findsOneWidget);

    await tester.tap(find.text('Type it in'));
    await flush(tester);

    expect(find.text(_title), findsNothing);
    expect(find.text('Type an amount first'), findsOneWidget);
    expect(find.text('Take a photo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no reader: Money sheet Add a key opens Settings', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    await _mount(tester, data);

    await tester.tap(find.text('Money').first);
    await flush(tester);
    final Finder scan = find.text('Scan a receipt');
    await tester.ensureVisible(scan);
    await tester.pump();
    await tester.tap(scan);
    await flush(tester);
    await tester.tap(find.text('Add a key'));
    await flush(tester);

    expect(find.text(_title), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Your own keys'), findsWidgets);
  });

  testWidgets('a reader opens Today, Food, Talk and Money photo flows', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    final MemoryKeys keys = MemoryKeys()..saved['claude'] = 'k3y4';
    await _agent(tester, data, 'claude');
    await _mount(tester, data, keys: keys);

    await _tapCamera(tester);
    expect(find.byType(PhotoPage), findsOneWidget);
    expect(find.text(_title), findsNothing);
    await tester.binding.handlePopRoute();
    await flush(tester);

    await tester.tap(find.text('Food').first);
    await flush(tester);
    final Finder photo = find.text('Photograph lunch');
    await tester.ensureVisible(photo);
    await tester.pump();
    await tester.tap(photo);
    await flush(tester);
    expect(find.byType(PhotoPage), findsOneWidget);
    expect(find.text(_title), findsNothing);
    await tester.binding.handlePopRoute();
    await flush(tester);

    await tester.tap(find.text('Money').first);
    await flush(tester);
    final Finder scan = find.text('Scan a receipt');
    await tester.ensureVisible(scan);
    await tester.pump();
    await tester.tap(scan);
    await flush(tester);
    expect(find.text(_title), findsNothing);
    expect(find.byType(AuroraBottomSheet), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await flush(tester);

    await tester.tap(find.text('Today').first);
    await flush(tester);
    tester.widget<TodayPage>(find.byType(TodayPage)).onOpenTalk!();
    await flush(tester);
    await _tapCamera(tester);
    expect(find.byType(PhotoPage), findsOneWidget);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the reader is read again at the next tap', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    final MemoryKeys keys = MemoryKeys();
    await _mount(tester, data, keys: keys);

    await _tapCamera(tester);
    expect(find.text(_title), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await flush(tester);
    expect(find.text(_title), findsNothing);

    await _agent(tester, data, 'claude');
    keys.saved['claude'] = 'k3y4';
    await _tapCamera(tester);

    expect(find.byType(PhotoPage), findsOneWidget);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('a second tap while the check is running does nothing', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    _teardown(tester, data);
    final _SlowKeys keys = _SlowKeys()..saved['claude'] = 'k3y4';
    await _agent(tester, data, 'claude');
    await _mount(tester, data, keys: keys);

    await tester.tap(find.byIcon(Icons.photo_camera_outlined).first);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.photo_camera_outlined).first);
    await tester.pump();

    await tester.runAsync(() async {
      keys.gate.complete();
      await Future<void>.delayed(Duration.zero);
    });
    await flush(tester);

    expect(find.byType(PhotoPage, skipOffstage: false), findsOneWidget);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
