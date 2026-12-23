import 'dart:async';
import 'dart:io';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/settings/settings_values.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// The real font: the test font is far wider.
Future<void> _loadFonts() async {
  final ByteData bytes = ByteData.sublistView(
    File('assets/fonts/AlbertSans.ttf').readAsBytesSync(),
  );
  await (FontLoader(
    'Albert Sans',
  )..addFont(Future<ByteData>.value(bytes))).load();
}

class _Port implements OwnServicesPort {
  _Port(this.items);
  final List<OwnServiceView> items;

  @override
  Future<List<OwnServiceView>> list() async => List<OwnServiceView>.of(items);
  @override
  Stream<List<OwnServiceView>> watch() =>
      const Stream<List<OwnServiceView>>.empty();
  @override
  Future<OwnServiceRemoval?> remove(String id) async => null;
  @override
  Future<OwnConnectResult> connect({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    AiCancelToken? cancel,
  }) async => const OwnConnectResult(status: OwnTestStatus.failed);
  @override
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;
  @override
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;
  @override
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  }) async => const OwnSpeakCheckResult(status: OwnTestStatus.failed);
  @override
  Future<OwnTestStatus> checkHears({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    Uint8List? audio,
    String fileExtension = 'wav',
    AiCancelToken? cancel,
  }) async => OwnTestStatus.failed;
  @override
  Future<OwnSaveResult> save({
    String? id,
    required String url,
    String? key,
    bool clearKey = false,
    String? name,
    List<OwnModel>? found,
    bool updateAi = false,
    String? ai,
    String? see,
    bool updateVoice = false,
    String? hear,
    String? say,
    String? sound,
  }) async => const OwnSaveFailure(OwnTestStatus.failed);
}

const String _longName =
    'An extraordinarily long OpenAI-compatible service name';
const String _longModel =
    'a-very-long-model-name-that-will-not-fit-on-one-line';

const OwnServiceView _service = OwnServiceView(
  id: 's1',
  name: _longName,
  url: 'https://example.com/v1',
  keyLast4: '9999',
  hasKey: true,
  found: <OwnModel>[],
  ai: _longModel,
  see: null,
  hear: null,
  say: null,
);

Widget _app(Env env, _Port port, ThemeData theme) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      ownServicesPortProvider.overrideWithValue(port),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: ListView(
          children: <Widget>[
            Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                final Map<String, Setting>? all = ref
                    .watch(settingsProvider)
                    .value;
                return KeysPane(v: SettingsValues(ref, all));
              },
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  for (final Brightness brightness in Brightness.values) {
    testWidgets(
      'keys pane and picker fit at 320 px, 200%, ${brightness.name}',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        tester.view.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.view.reset);
        addTearDown(
          tester.view.platformDispatcher.clearTextScaleFactorTestValue,
        );
        final Env env = Env();
        addTearDown(env.close);
        await env.settings.setString(kPreferredAgentSetting, 's1');
        await env.settings.setString(kVoiceProviderSetting, 's1');

        await tester.pumpWidget(
          _app(
            env,
            _Port(<OwnServiceView>[_service]),
            brightness == Brightness.dark
                ? AuroraThemeData.dark()
                : AuroraThemeData.light(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('AI agent').first);
        await tester.pumpAndSettle();
        expect(find.text('+ Add another service'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Long names stay on one line and end in an ellipsis.
        final Text name = tester.widget<Text>(
          find.text(_longName, skipOffstage: false).first,
        );
        expect(name.maxLines, 1);
        expect(name.overflow, TextOverflow.ellipsis);
        final Text model = tester.widget<Text>(
          find.text(_longModel, skipOffstage: false).first,
        );
        expect(model.maxLines, 1);
        expect(model.overflow, TextOverflow.ellipsis);

        // The sheet scrolls when its list is longer than the screen.
        await tester.ensureVisible(find.text('+ Add another service'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
    );
  }
}
