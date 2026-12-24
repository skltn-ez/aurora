import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/src/voice_service.dart'
    show kVoiceServiceSetting;
import 'package:aurora/ui/settings/own_service_rows.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_rows.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(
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
      home: const Scaffold(body: SettingsPage(initialPane: 'talk')),
    ),
  );
}

void main() {
  for (final Brightness brightness in Brightness.values) {
    testWidgets('the read aloud row fits in ${brightness.name} at large text', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Env env = Env();
      addTearDown(env.close);

      await tester.pumpWidget(_app(env, brightness: brightness, scale: 2));
      await tester.pumpAndSettle();

      expect(find.text('Read answers aloud'), findsOneWidget);
      expect(find.text('Always'), findsOneWidget);
      expect(find.text('When I speak'), findsOneWidget);
      expect(find.text('Never'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the pick row writes the new setting', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env));
    await tester.pumpAndSettle();

    Finder rowFinder() => find.ancestor(
      of: find.text('Read answers aloud'),
      matching: find.byType(SettingsPickRow<String>),
    );
    expect(
      tester.widget<SettingsPickRow<String>>(rowFinder()).selected,
      'spoken',
    );

    await tester.tap(find.text('Always'));
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.readAloudWhen), 'always');

    await tester.ensureVisible(find.text('Never'));
    await tester.pump();
    await tester.tap(find.text('Never'));
    await tester.pumpAndSettle();
    expect(await env.settings.getString(SettingKeys.readAloudWhen), 'never');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old read aloud switch on shows Always', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.db.customStatement(
      "DELETE FROM settings WHERE key = '${SettingKeys.readAloudWhen}'",
    );
    await env.settings.setBool(SettingKeys.readAloud, true);

    await tester.pumpWidget(_app(env));
    await tester.pumpAndSettle();

    final Finder row = find.ancestor(
      of: find.text('Read answers aloud'),
      matching: find.byType(SettingsPickRow<String>),
    );
    expect(tester.widget<SettingsPickRow<String>>(row).selected, 'always');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the own voice switch shows only for a speaking key service', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);

    await tester.pumpWidget(_app(env));
    await tester.pumpAndSettle();
    expect(find.text('Use my OpenAI voice'), findsNothing);

    await env.settings.setString(kVoiceServiceSetting, 'openai');
    await tester.pumpAndSettle();
    expect(find.text('Use my OpenAI voice'), findsOneWidget);
    expect(
      find.text('Sounds more natural and uses your credit'),
      findsOneWidget,
    );
    expect(await env.settings.getBool(SettingKeys.readAloudOwnVoice), isFalse);

    await tester.tap(find.bySemanticsLabel('Use my OpenAI voice'));
    await tester.pumpAndSettle();
    expect(await env.settings.getBool(SettingKeys.readAloudOwnVoice), isTrue);

    await env.settings.setString(kVoiceServiceSetting, 'eleven');
    await tester.pumpAndSettle();
    expect(find.text('Use my ElevenLabs voice'), findsOneWidget);

    await env.settings.setString(kVoiceServiceSetting, 'phone');
    await tester.pumpAndSettle();
    expect(find.text('Use my ElevenLabs voice'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('the voice name helper only names services that can speak', () {
    OwnServiceView own({String? say}) => OwnServiceView(
      id: 'own_1',
      name: 'Kitchen',
      url: 'https://example.test/v1',
      keyLast4: null,
      hasKey: false,
      found: const <OwnModel>[],
      say: say,
    );

    expect(speakableVoiceName('phone', const <OwnServiceView>[]), isNull);
    expect(speakableVoiceName('openai', const <OwnServiceView>[]), 'OpenAI');
    expect(
      speakableVoiceName('deepgram', const <OwnServiceView>[]),
      'Deepgram',
    );
    expect(speakableVoiceName('own_1', <OwnServiceView>[own()]), isNull);
    expect(
      speakableVoiceName('own_1', <OwnServiceView>[own(say: 'tts-1')]),
      'Kitchen',
    );
  });
}
