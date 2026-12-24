import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/insights/analytics_pane.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// A [KeyStore] that accepts any well-formed key and remembers only the
/// last four characters, like the real one must.
class _FakeKeyStore implements KeyStore {
  final Map<String, String> keys = <String, String>{};

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async => Map<String, String>.of(keys);

  @override
  Future<KeySaveResult> save(String providerId, String key) async {
    final String last4 = key.substring(key.length - 4);
    keys[providerId] = last4;
    return KeySaved(last4);
  }

  @override
  Future<void> remove(String providerId) async {
    keys.remove(providerId);
  }

  @override
  Future<bool> test(String providerId) async => keys.containsKey(providerId);
}

Widget _app(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  KeyStore? keyStore,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (keyStore != null) keyStoreProvider.overrideWithValue(keyStore),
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

/// Ages past the toast's five seconds so no SnackBar timer is pending when
/// the test ends.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

/// Pumps [pane] at 360 px with 200% text, drags the whole list both ways so
/// every row builds, and fails on any overflow exception.
Future<void> _checkPane(
  WidgetTester tester,
  Env env, {
  required String pane,
  required Brightness brightness,
  KeyStore? keyStore,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    _app(
      env,
      SettingsPage(
        key: UniqueKey(),
        initialPane: pane,
        analyticsBuilder: (VoidCallback onBack) =>
            AnalyticsPane(onBack: onBack),
      ),
      brightness: brightness,
      textScale: 2,
      keyStore: keyStore,
    ),
  );
  await tester.pumpAndSettle();

  expect(
    find.text(settingsPaneTitles[pane]!),
    findsWidgets,
    reason: 'pane $pane in ${brightness.name}',
  );

  final Finder list = find.byType(pane == 'log' ? CustomScrollView : ListView);
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, -600));
    await tester.pump();
  }
  for (int step = 0; step < 10; step++) {
    await tester.drag(list, const Offset(0, 600));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(
    tester.takeException(),
    isNull,
    reason: 'pane $pane ${brightness.name}',
  );
}

void main() {
  testWidgets('the list shows the name card and every pane', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const SettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('What I call you'), findsOneWidget);

    final Finder scrollable = find.byType(Scrollable).first;
    for (final MapEntry<String, String> pane in settingsPaneTitles.entries) {
      // Use on your computer has no link provider in this test.
      if (pane.key == 'web') continue;
      await tester.scrollUntilVisible(
        find.text(pane.value),
        200,
        scrollable: scrollable,
      );
      expect(find.text(pane.value), findsOneWidget, reason: pane.value);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Talk and camera offers send after speaking, off by default', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env, const SettingsPage(initialPane: 'talk')));
    await tester.pumpAndSettle();

    expect(find.text('Send when I stop talking'), findsOneWidget);
    expect(find.text('Off: your words wait for you to check'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Send when I stop talking')).dy,
      greaterThan(tester.getTopLeft(find.text('Ask before adding')).dy),
    );
    expect(await env.settings.getBool(SettingKeys.sendAfterSpeaking), isFalse);

    await tester.tap(find.bySemanticsLabel('Send when I stop talking'));
    await tester.pumpAndSettle();
    expect(await env.settings.getBool(SettingKeys.sendAfterSpeaking), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('every pane fits at 360px 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      for (final String pane in settingsPaneTitles.keys) {
        await _checkPane(tester, env, pane: pane, brightness: brightness);
      }
    });
  }

  testWidgets('the analytics pane comes from analyticsBuilder', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(
      _app(
        env,
        SettingsPage(
          initialPane: 'log',
          analyticsBuilder: (VoidCallback onBack) => Column(
            children: <Widget>[
              const Text('Analytics body'),
              TextButton(onPressed: onBack, child: const Text('Back to list')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The pane brings its own header, so Settings adds none.
    expect(find.text('Analytics'), findsNothing);
    expect(find.text('Analytics body'), findsOneWidget);

    await tester.tap(find.text('Back to list'));
    await tester.pumpAndSettle();
    expect(find.text('What I call you'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings writes land in the repository', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    // Goals: the Calories stepper.
    await tester.pumpWidget(
      _app(env, SettingsPage(key: UniqueKey(), initialPane: 'goals')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More, Calories'));
    await tester.pumpAndSettle();
    expect(await env.settings.getInt(SettingKeys.kcalGoal), 2150);

    // Appearance: pick Dark.
    await tester.pumpWidget(
      _app(env, SettingsPage(key: UniqueKey(), initialPane: 'today')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.theme), 'dark');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved key shows only its last four and the full key never '
      'reaches the widget tree', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    final _FakeKeyStore store = _FakeKeyStore();
    const String key = 'sk-ant-api03-abcdefghijklmnop';

    await tester.pumpWidget(
      _app(env, const SettingsPage(initialPane: 'keys'), keyStore: store),
    );
    await tester.pumpAndSettle();

    // Pick Claude as the agent: its row opens the picker, and with no key
    // yet the picker closes and the key sheet opens.
    await tester.tap(find.text('AI agent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    expect(find.text('Add Claude key'), findsOneWidget);

    // The field is obscured with suggestions and autocorrect off.
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.obscureText, isTrue);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);

    await tester.enterText(find.byType(TextField).first, key);
    await tester.pump();
    await tester.tap(find.text('Save key'));
    await tester.pumpAndSettle();

    // Back on the pane: the pick stuck and only the last four are shown.
    expect(store.keys['claude'], 'mnop');
    expect(await env.settings.getString('preferredAgent'), 'claude');
    expect(find.textContaining('key ends in mnop'), findsOneWidget);

    // The full key is nowhere in the tree.
    for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
      expect(t.data ?? '', isNot(contains(key)));
      expect(t.data ?? '', isNot(contains('sk-ant-api03')));
    }
    expect(find.textContaining(key), findsNothing);
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });
}
