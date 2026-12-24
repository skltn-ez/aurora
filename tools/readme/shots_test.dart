/// Takes the README's screenshots from the real app, with made-up data.
///
/// It lives outside `test/` so the normal test run skips it. See README.md in
/// this folder for the command. The pictures land in `build/readme/`.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/agent/remote/support.dart';
import '../../test/shell/support.dart';

const Size _phone = Size(390, 844);
const double _ratio = 3;
final GlobalKey _frame = GlobalKey();

/// The real app and the real built-in assistant. Nothing reaches a network.
ShellEnv _env(Env data) {
  final ShellEnv base = buildShellEnv(data);
  final AiTransport transport = transportFor(
    MockClient((request) async => throw StateError('no network here')),
  );
  return ShellEnv(
    db: base.db,
    clock: base.clock,
    services: base.services,
    keys: base.keys,
    voice: base.voice,
    assistant: AssistantEngine(
      db: data.db,
      ctx: data.ctx,
      remote: RemoteAgent(
        vault: KeyVault(store: MemorySecretStore(), transport: transport),
        transport: transport,
      ),
      settings: data.settings,
      chat: data.chat,
      tasks: data.tasks,
      habits: data.habits,
      food: data.food,
      money: data.money,
      calendar: data.calendar,
      memory: data.memory,
      history: data.history,
      groups: data.groups,
    ),
    updates: base.updates,
    calendars: base.calendars,
    reminders: base.reminders,
    data: base.data,
  );
}

/// The app's own sample data, plus events and wishes, which it leaves out.
Future<void> _seed(
  Env data, {
  String look = 'aurora',
  bool dark = false,
}) async {
  await SampleData(data.db, data.ctx).add();
  await data.tasks.deleteTask('sample-task-late');
  final String today = data.ctx.today();
  await data.settings.setBool(ShellKeys.welcomeDone, true);
  await data.settings.setBool(ShellKeys.notificationsAsked, true);
  await data.settings.setString(SettingKeys.userName, 'Maya');
  await data.settings.setString(SettingKeys.colourLook, look);
  await data.settings.setString(SettingKeys.theme, dark ? 'dark' : 'light');
  await data.settings.setBool(SettingKeys.playfulGreetings, false);
  await data.settings.setBool(SettingKeys.noticePatterns, false);
  await data.money.addTransaction(
    day: '${today.substring(0, 8)}01',
    kind: 'income',
    amountMinor: 4500000,
    categoryId: 'salary',
    note: 'Salary',
  );
  await data.calendar.upsertEvent(
    title: 'Project review',
    day: today,
    startMinutes: 10 * 60,
    endMinutes: 10 * 60 + 45,
    source: 'phone',
  );
  await data.calendar.upsertEvent(
    title: 'Lunch with Dev',
    day: today,
    startMinutes: 13 * 60,
    endMinutes: 14 * 60,
    source: 'phone',
  );
  final Wish headphones = await data.wishes.addWish(
    name: 'Headphones',
    priceMinor: 1800000,
    plan: 'amount',
    monthlyMinor: 300000,
    savedAlreadyMinor: 900000,
  );
  await data.wishes.setAside(headphones.id, 300000);
  await data.wishes.addWish(
    name: 'Weekend trip to Pokhara',
    priceMinor: 2500000,
    plan: 'amount',
    monthlyMinor: 250000,
    savedAlreadyMinor: 500000,
  );
}

Future<void> _loadFonts() async {
  final List<dynamic> families = jsonDecode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<dynamic>;
  for (final dynamic family in families) {
    final FontLoader loader = FontLoader(family['family'] as String);
    for (final dynamic font in family['fonts'] as List<dynamic>) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final RenderRepaintBoundary box =
        _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await box.toImage(pixelRatio: _ratio);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final File file = File('build/readme/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _open(WidgetTester tester, Env data) async {
  tester.view.devicePixelRatio = _ratio;
  tester.view.physicalSize = _phone * _ratio;
  tester.view.padding = const FakeViewPadding(top: 47 * _ratio);
  tester.view.viewPadding = const FakeViewPadding(top: 47 * _ratio);
  addTearDown(tester.view.reset);
  final ShellEnv env = _env(data);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(env.dispose);
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
    ),
  );
  await flush(tester);
  await flush(tester);
}

Future<void> _tab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).last);
  await flush(tester);
}

Future<void> _go(WidgetTester tester, String path) async {
  GoRouter.of(tester.element(find.byType(ShellScreen, skipOffstage: false)))
      .push(path);
  await flush(tester);
}

/// Types a sentence into Talk and sends it.
Future<void> _say(WidgetTester tester, String line) async {
  await tester.enterText(find.byType(EditableText).first, line);
  tester.testTextInput.receiveAction(TextInputAction.done);
  await flush(tester);
  await flush(tester);
}

Future<void> _back(WidgetTester tester) async {
  GoRouter.of(tester.element(find.byType(ShellScreen, skipOffstage: false)))
      .pop();
  await flush(tester);
}

void main() {
  setUpAll(_loadFonts);

  // A Friday, 8:40 in the morning unless a screen needs another time.
  Env day(int hour) => Env(now: DateTime.utc(2026, 12, 18, hour, 40));

  void shots(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    String look = 'aurora',
    bool dark = false,
    int hour = 8,
  }) {
    testWidgets(name, (WidgetTester tester) async {
      debugDisableShadows = false;
      try {
        final Env data = day(hour);
        await tester.runAsync(() => _seed(data, look: look, dark: dark));
        await _open(tester, data);
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    });
  }

  shots('screens', (WidgetTester tester) async {
    await _shoot(tester, 'today');
    await _tab(tester, 'Money');
    await _shoot(tester, 'money');
    await _tab(tester, 'Insights');
    await _shoot(tester, 'insights');
    for (final String part in <String>['Habits', 'Calories']) {
      await tester.tap(find.text(part).first);
      await flush(tester);
      await _shoot(tester, 'insights-${part.toLowerCase()}');
    }
    await _go(tester, '/habits');
    await _shoot(tester, 'habits');
    await _back(tester);
    await _go(tester, '/money/wishlist');
    await _shoot(tester, 'wishlist');
    await _back(tester);
    await _go(tester, '/agenda');
    await _shoot(tester, 'agenda');
    await _back(tester);
    await _go(tester, '/settings');
    await _shoot(tester, 'settings');
  });

  shots('food', (WidgetTester tester) async {
    await _go(tester, '/talk');
    await _say(tester, 'ate a banana and yogurt for snack');
    await _say(tester, 'had dal bhat for dinner');
    await _back(tester);
    await _tab(tester, 'Food');
    await _shoot(tester, 'food');
  }, hour: 19);

  shots('talk', (WidgetTester tester) async {
    await _go(tester, '/talk');
    for (final String line in <String>[
      'remind me to call mom tomorrow at 6 pm',
      'spent 450 on lunch',
    ]) {
      await _say(tester, line);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await flush(tester);
    await _shoot(tester, 'talk');
  });

  for (final String look in <String>[
    'aurora',
    'sand',
    'lagoon',
    'plum',
    'rose',
    'ink',
  ]) {
    for (final bool dark in <bool>[false, true]) {
      final String name = '$look-${dark ? 'dark' : 'light'}';
      shots(
        name,
        (WidgetTester tester) async {
          await _shoot(tester, 'theme-$name');
        },
        look: look,
        dark: dark,
      );
    }
  }
}
