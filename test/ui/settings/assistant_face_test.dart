import 'dart:ui' show Tristate;

import 'package:aurora/app.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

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

Widget _paneApp(
  Env env, {
  Brightness brightness = Brightness.light,
  double scale = 1,
}) {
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
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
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
    await tester.drag(list, const Offset(0, -500));
    await tester.pump();
  }
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, 500));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the Assistant row picks a face, adds History and Undoes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await tester.pumpWidget(_appOnAppearance(env));
    await tester.pumpAndSettle();
    final SemanticsHandle handle = tester.ensureSemantics();

    expect(find.text('Assistant'), findsOneWidget);
    for (final AuroraFaceKind kind in AuroraFaceKind.values) {
      final SemanticsNode node = tester.getSemantics(
        find.bySemanticsLabel(kind.name),
      );
      expect(node.flagsCollection.isButton, isTrue, reason: kind.name);
      expect(
        node.flagsCollection.isSelected,
        kind == AuroraFaceKind.smile ? Tristate.isTrue : Tristate.isFalse,
        reason: kind.name,
      );
    }

    await tester.tap(find.bySemanticsLabel('Pip'));
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.assistantFace), 'pip');
    final List<ChangeLog> rows = await env.db.select(env.db.changeLogs).get();
    expect(
      rows.map((ChangeLog r) => r.summary),
      contains('Assistant changed to Pip'),
    );

    final UndoResult? undone = await env.history.undoLatest();
    expect(undone, isA<UndoApplied>());
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.assistantFace), 'smile');
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('an unknown stored face shows Smile as chosen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString(SettingKeys.assistantFace, 'ghost');

    await tester.pumpWidget(_paneApp(env));
    await tester.pumpAndSettle();
    final SemanticsHandle handle = tester.ensureSemantics();
    final SemanticsNode smile = tester.getSemantics(
      find.bySemanticsLabel('Smile'),
    );
    expect(smile.flagsCollection.isSelected, Tristate.isTrue);
    final SemanticsNode dot = tester.getSemantics(find.bySemanticsLabel('Dot'));
    expect(dot.flagsCollection.isSelected, Tristate.isFalse);
    handle.dispose();
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets(
      'the face picker fits at 360 wide with 200% text in ${brightness.name}',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final Env env = Env();
        addTearDown(env.close);

        await tester.pumpWidget(
          _paneApp(env, brightness: brightness, scale: 2),
        );
        await tester.pumpAndSettle();
        await _scrollAll(tester);
        expect(tester.takeException(), isNull, reason: brightness.name);
      },
    );
  }

  test(
    'the default face is Smile and it survives export and restore',
    () async {
      final Env source = Env();
      addTearDown(source.close);
      expect(
        await source.settings.getString(SettingKeys.assistantFace),
        'smile',
      );

      await source.settings.setString(SettingKeys.assistantFace, 'dot');
      final String json = await source.export.exportJson();

      final Env target = Env();
      addTearDown(target.close);
      await RestoreService(target.db).restore(json);
      expect(await target.settings.getString(SettingKeys.assistantFace), 'dot');
    },
  );
}
