import 'dart:async';

import 'package:aurora/app.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('paints a blank themed frame while the database opens', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Completer<ShellEnv> opening = Completer<ShellEnv>();
    final Env data = shellEnvData();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => data.close());
    });

    await tester.pumpWidget(
      AuroraBoot(opener: () => opening.future, router: buildAuroraRouter()),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text('Get started'), findsNothing);

    opening.complete(buildShellEnv(data));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets(
    'a database that will not open shows Try again, and retry opens it',
    (WidgetTester tester) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => data.close());
      });
      int attempts = 0;

      await tester.pumpWidget(
        AuroraBoot(
          opener: () async {
            attempts++;
            if (attempts == 1) throw StateError('file is locked');
            return buildShellEnv(data);
          },
          router: buildAuroraRouter(),
        ),
      );
      await settle(tester);

      expect(find.text("Aurora couldn't open its data."), findsOneWidget);
      expect(
        find.text('Nothing was deleted. Try again in a moment.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(attempts, 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Get started'), findsOneWidget);
    },
  );

  testWidgets('the app takes the theme from the theme setting', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    final ShellEnv env = buildShellEnv(data);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => data.close());
    });
    await tester.runAsync(() => data.settings.setString('theme', 'dark'));

    await tester.pumpWidget(
      AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
    );
    await settle(tester);

    final MaterialApp app = tester.widget<MaterialApp>(
      find.byType(MaterialApp),
    );
    expect(app.themeMode, ThemeMode.dark);
    expect(themeModeOf(null), ThemeMode.system);
  });
}
