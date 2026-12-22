import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/welcome/welcome_flow.dart';
import 'package:aurora/ui/welcome/welcome_keys.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  SettingsRepository? settings,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (settings != null)
        settingsRepositoryProvider.overrideWithValue(settings),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

void main() {
  testWidgets('welcome walks three steps and saves name and goal', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;

    await tester.pumpWidget(_app(env, WelcomeFlow(onDone: () async => done++)));
    await tester.pumpAndSettle();

    // Step 0: the greeting and the design's words, without promising photo
    // counting before a service can read photos.
    expect(find.text("Hi, I'm Aurora"), findsOneWidget);
    expect(
      find.text(
        'Just tell me things. I keep your tasks, habits and spending, '
        'count your calories, and point out what to change.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('photo'), findsNothing);
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    // Step 1: the name.
    expect(find.text('What should I call you?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Devin');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 2: the calorie goal, bumped once with the stepper.
    expect(find.text('Your daily calories'), findsOneWidget);
    expect(find.text('2,100 kcal'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('More, daily calories'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More, daily calories'));
    await tester.pumpAndSettle();
    expect(find.text('2,150 kcal'), findsOneWidget);

    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();

    expect(done, 1);
    expect(await env.settings.getString(WelcomeKeys.userName), 'Devin');
    expect(await env.settings.getInt(SettingKeys.kcalGoal), 2150);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome saves the goal even with an empty name', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;

    await tester.pumpWidget(_app(env, WelcomeFlow(onDone: () async => done++)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();

    expect(done, 1);
    expect(await env.settings.getString(WelcomeKeys.userName), isNull);
    expect(await env.settings.getInt(SettingKeys.kcalGoal), 2100);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome back keeps what was typed', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;

    await tester.pumpWidget(_app(env, WelcomeFlow(onDone: () async => done++)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Devin');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Your daily calories'), findsOneWidget);

    // System back walks to the name step instead of leaving the flow.
    final NavigatorState nav = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('What should I call you?'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Devin',
    );

    // Forward again and finish: the kept name is what gets saved.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(await env.settings.getString(WelcomeKeys.userName), 'Devin');
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome treats a blank name as empty', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;

    await tester.pumpWidget(_app(env, WelcomeFlow(onDone: () async => done++)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();

    expect(done, 1);
    expect(await env.settings.getString(WelcomeKeys.userName), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a double tap on the last button finishes once', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;
    final Completer<void> gate = Completer<void>();

    await tester.pumpWidget(
      _app(
        env,
        WelcomeFlow(
          onDone: () {
            done++;
            return gate.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start my day'));
    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();
    expect(done, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save shows a message and keeps the user there', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    var done = 0;

    await tester.pumpWidget(
      _app(
        env,
        WelcomeFlow(onDone: () async => done++),
        settings: _FailingSettings(env.db, env.ctx),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start my day'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't save. Try again."), findsOneWidget);
    expect(find.text('Your daily calories'), findsOneWidget);
    expect(find.text('Start my day'), findsOneWidget);
    expect(done, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome fits at 360px 2x text in dark', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(
      _app(env, const WelcomeFlow(onDone: _noop), brightness: Brightness.dark),
    );
    await tester.pumpAndSettle();
    expect(find.text("Hi, I'm Aurora"), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

/// A settings repository whose int writes fail, for the save-error path.
class _FailingSettings extends SettingsRepository {
  _FailingSettings(super.db, super.ctx);

  @override
  Future<void> setInt(String key, int value, {String who = 'user'}) =>
      throw StateError('disk full');
}

Future<void> _noop() async {}
