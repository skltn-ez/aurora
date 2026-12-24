import 'dart:ui' show Tristate;

import 'package:aurora/app.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// The whole app, with the Appearance pane as its only page, so a saved
/// colour look is applied through the same path as on the phone.
Widget _appOnAppearance(Env env) {
  final GoRouter router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            SettingsPage(key: UniqueKey(), initialPane: 'today'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: AuroraApp(router: router),
  );
}

/// The Appearance pane alone, at a chosen width and text scale, for layout.
Widget _paneApp(Env env, {required Brightness brightness}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        );
      },
      home: Scaffold(
        body: SettingsPage(key: UniqueKey(), initialPane: 'today'),
      ),
    ),
  );
}

Future<void> _scrollAll(WidgetTester tester) async {
  final Finder list = find.byType(ListView);
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, -600));
    await tester.pump();
  }
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, 600));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'tapping Plum saves it, applies it, and Undo brings Aurora back',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_appOnAppearance(env));
      await tester.pumpAndSettle();
      expect(await env.settings.getString(SettingKeys.colourLook), 'aurora');

      await tester.tap(find.text('Plum'));
      await tester.pumpAndSettle();

      expect(await env.settings.getString(SettingKeys.colourLook), 'plum');
      // The theme setting is never changed by a colour look.
      expect(await env.settings.getString(SettingKeys.theme), 'auto');
      // Applied: the app now draws Plum's accent.
      final AuroraTheme theme = AuroraTheme.of(
        tester.element(find.byType(SettingsPage)),
      );
      expect(
        theme.colors.accent,
        AuroraLook.plum.colors(Brightness.light).accent,
      );

      // The change is in History with the theme's name, not its id.
      final List<ChangeLog> rows = await env.db.select(env.db.changeLogs).get();
      expect(
        rows.map((ChangeLog r) => r.summary),
        contains('Colours changed to Plum'),
      );

      final UndoResult? undone = await env.history.undoLatest();
      expect(undone, isA<UndoApplied>());
      await tester.pumpAndSettle();
      expect(await env.settings.getString(SettingKeys.colourLook), 'aurora');
      expect(await env.settings.getString(SettingKeys.theme), 'auto');
      expect(
        AuroraTheme.of(tester.element(find.byType(SettingsPage))).colors.accent,
        AuroraLook.aurora.colors(Brightness.light).accent,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('each look is one button with its name and selected state', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString(SettingKeys.colourLook, 'lagoon');

    await tester.pumpWidget(_paneApp(env, brightness: Brightness.light));
    await tester.pumpAndSettle();
    final SemanticsHandle handle = tester.ensureSemantics();

    for (final AuroraLook look in AuroraLook.values) {
      final node = tester.getSemantics(find.bySemanticsLabel(look.name));
      expect(node.flagsCollection.isButton, isTrue, reason: look.name);
      expect(
        node.flagsCollection.isSelected,
        look == AuroraLook.lagoon ? Tristate.isTrue : Tristate.isFalse,
        reason: look.name,
      );
      final Size size = tester.getSize(find.bySemanticsLabel(look.name));
      expect(size.height, greaterThanOrEqualTo(48), reason: look.name);
    }
    expect(find.text('Cool blue-green.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('the looks fit at 320px with 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_paneApp(env, brightness: brightness));
      await tester.pumpAndSettle();
      expect(find.text('Colours'), findsOneWidget);
      await _scrollAll(tester);
      expect(tester.takeException(), isNull, reason: brightness.name);
    });
  }

  testWidgets('the Light or dark row keeps its old choices', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_appOnAppearance(env));
    await tester.pumpAndSettle();
    expect(find.text('Light or dark'), findsOneWidget);
    expect(find.text('Theme'), findsNothing);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.theme), 'dark');
    expect(await env.settings.getString(SettingKeys.colourLook), 'aurora');
    expect(tester.takeException(), isNull);
  });

  group('lookOf', () {
    Map<String, Setting> settings({String? look, String theme = 'auto'}) {
      return <String, Setting>{
        SettingKeys.theme: Setting(
          key: SettingKeys.theme,
          type: 'string',
          value: theme,
        ),
        if (look != null)
          SettingKeys.colourLook: Setting(
            key: SettingKeys.colourLook,
            type: 'string',
            value: look,
          ),
      };
    }

    test('a stored look is used, whatever the light or dark setting', () {
      expect(lookOf(settings(look: 'plum')), AuroraLook.plum);
      expect(lookOf(settings(look: 'plum', theme: 'dark')), AuroraLook.plum);
      expect(lookOf(settings(look: 'rose', theme: 'light')), AuroraLook.rose);
      // Match phone keeps the chosen look too.
      expect(lookOf(settings(look: 'sand', theme: 'auto')), AuroraLook.sand);
    });

    test('an unknown value or no setting yet is Aurora', () {
      expect(lookOf(settings(look: 'neon')), AuroraLook.aurora);
      expect(lookOf(settings()), AuroraLook.aurora);
      expect(lookOf(null), AuroraLook.aurora);
    });
  });
}
