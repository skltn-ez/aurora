import 'package:aurora/app_providers.dart';
import 'package:aurora/ui/money/category_sheet.dart';
import 'package:aurora/ui/settings/money_pane.dart';
import 'package:aurora/ui/settings/settings_values.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home, {double scale = 1, bool dark = false}) =>
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      ),
    );

Widget _pane() => Consumer(
  builder: (BuildContext context, WidgetRef ref, _) => SingleChildScrollView(
    child: MoneyPane(
      v: SettingsValues(ref, ref.watch(settingsProvider).value ?? const {}),
    ),
  ),
);

void main() {
  void phone(WidgetTester tester, [Size size = const Size(390, 844)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<int?> fun(Env env) async =>
      (await env.money.categoryById('fun'))!.monthlyLimitMinor;

  Finder limitButton(String name) =>
      find.bySemanticsLabel(RegExp('^Type $name, now '));

  testWidgets('a limit in Settings takes any typed amount', (
    WidgetTester tester,
  ) async {
    phone(tester);
    final Env env = Env();
    addTearDown(env.close);
    await tester.pumpWidget(_app(env, _pane()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(limitButton('Fun'));
    await tester.tap(limitButton('Fun'));
    await tester.pumpAndSettle();
    expect(find.text('Fun limit'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    await tester.tap(find.text('Set limit'));
    await tester.pumpAndSettle();
    expect(find.text('The amount must be more than zero.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '1237');
    await tester.pump();
    await tester.tap(find.text('Set Rs 1,237'));
    await tester.pumpAndSettle();
    expect(await fun(env), 123700);
    expect(find.text('Rs 1,237'), findsOneWidget);

    // The buttons step on from there, and never below Rs 500.
    await tester.tap(find.bySemanticsLabel('Less, Fun'));
    await tester.pumpAndSettle();
    expect(await fun(env), 73700);
    await tester.tap(find.bySemanticsLabel('Less, Fun'));
    await tester.pumpAndSettle();
    expect(await fun(env), 50000);
    await tester.tap(find.bySemanticsLabel('Less, Fun'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(await fun(env), 50000);

    // A typed amount may be lower, and minus does not raise it.
    await tester.tap(limitButton('Fun'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(await fun(env), 7500);
    await tester.tap(find.bySemanticsLabel('Less, Fun'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(await fun(env), 7500);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('the category sheet takes a typed limit and saves it', (
    WidgetTester tester,
  ) async {
    phone(tester);
    final Env env = Env();
    addTearDown(env.close);
    await tester.pumpWidget(
      _app(
        env,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => showCategorySheet(context, categoryId: 'fun'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(limitButton('monthly limit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1450.50');
    await tester.pump();
    await tester.tap(find.text('Set Rs 1,450.50'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 1,450.50'), findsOneWidget);
    await tester.tap(find.text('Save Fun'));
    await tester.pumpAndSettle();
    expect(await fun(env), 145050);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  for (final bool dark in [false, true]) {
    testWidgets('the limit sheet fits at 360px 2x text, dark: $dark', (
      WidgetTester tester,
    ) async {
      phone(tester, const Size(360, 740));
      final Env env = Env();
      addTearDown(env.close);
      await tester.pumpWidget(_app(env, _pane(), scale: 2, dark: dark));
      await tester.pumpAndSettle();
      await tester.ensureVisible(limitButton('Fun'));
      await tester.tap(limitButton('Fun'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '999999999999');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
