import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/settings/settings_values.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

class _Removal implements OwnServiceRemoval {
  _Removal(this.port, this.service);
  final _Port port;
  final OwnServiceView service;
  bool _done = false;
  @override
  bool get removed => true;
  @override
  Future<bool> restore() async {
    if (_done) return false;
    _done = true;
    port._items.add(service);
    port._emit();
    return true;
  }
}

class _Port implements OwnServicesPort {
  _Port([List<OwnServiceView> initial = const <OwnServiceView>[]])
    : _items = List<OwnServiceView>.of(initial);
  final List<OwnServiceView> _items;
  final StreamController<List<OwnServiceView>> _changes =
      StreamController<List<OwnServiceView>>.broadcast();
  bool removeFails = false;
  int removeCalls = 0;
  void _emit() => _changes.add(List<OwnServiceView>.of(_items));

  @override
  Future<List<OwnServiceView>> list() async => List<OwnServiceView>.of(_items);
  @override
  Stream<List<OwnServiceView>> watch() => _changes.stream;
  @override
  Future<OwnServiceRemoval?> remove(String id) async {
    removeCalls++;
    if (removeFails) return null;
    final int i = _items.indexWhere((OwnServiceView s) => s.id == id);
    if (i < 0) return null;
    final OwnServiceView removed = _items.removeAt(i);
    _emit();
    return _Removal(this, removed);
  }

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

class _Keys implements KeyStore {
  final Map<String, String> keys = <String, String>{};
  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;
  @override
  Future<Map<String, String>> savedKeys() async => Map<String, String>.of(keys);
  @override
  Future<KeySaveResult> save(String providerId, String key) async =>
      const KeyRejected('no');
  @override
  Future<void> remove(String providerId) async => keys.remove(providerId);
  @override
  Future<bool> test(String providerId) async => false;
}

OwnServiceView _svc({
  String id = 's1',
  String name = 'MyBox',
  String? ai = 'gpt-4o',
  String? see,
  String? hear,
  String? say,
}) {
  return OwnServiceView(
    id: id,
    name: name,
    url: 'https://secret.example.com/v1',
    keyLast4: '9999',
    hasKey: true,
    found: const <OwnModel>[],
    ai: ai,
    see: see,
    hear: hear,
    say: say,
  );
}

Widget _app(Env env, _Port port, {KeyStore? ks, ThemeData? theme}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      ownServicesPortProvider.overrideWithValue(port),
      if (ks != null) keyStoreProvider.overrideWithValue(ks),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? AuroraThemeData.light(),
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

Future<void> _pump(
  WidgetTester tester,
  Env env,
  _Port port, {
  KeyStore? ks,
  ThemeData? theme,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(_app(env, port, ks: ks, theme: theme));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pump(const Duration(milliseconds: 100));
}

/// Taps the button at the end of the sheet, and waits for the sheet to close.
Future<void> _tapRemove(WidgetTester tester) async {
  final Finder button = find.text('Remove this service');
  await tester.ensureVisible(button);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(button);
  for (int i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('own services pane', () {
    testWidgets('rule 1/2/6: options, wrap, choose ready service, missing id', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.settings.setString(kPreferredAgentSetting, 'gone');
      final _Port port = _Port(<OwnServiceView>[
        _svc(id: 's1', name: 'MyBox', ai: 'gpt-4o', see: 'gpt-4o'),
      ]);
      await _pump(tester, env, port);
      // Rule 6: missing id shows as Built in.
      expect(find.text('Built in'), findsWidgets);
      // Rule 1: built-ins, saved service name, + OpenAI-compatible.
      expect(find.text('Claude'), findsOneWidget);
      expect(find.text('MyBox'), findsWidgets);
      expect(find.text('+ OpenAI-compatible'), findsWidgets);
      // Rule 2: choosing ready saved service stores id.
      await tester.tap(find.text('MyBox').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(await env.settings.getString(kPreferredAgentSetting), 's1');
      // Rule 6: no crash, toast has no secret.
      expect(find.textContaining('secret.example.com'), findsNothing);
      expect(find.textContaining('9999'), findsNothing);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rule 2: no-model service opens sheet; close changes nothing; add opens empty sheet',
      (WidgetTester tester) async {
        final Env env = Env();
        addTearDown(env.close);
        final _Port port = _Port(<OwnServiceView>[
          _svc(id: 's2', name: 'NoModel', ai: null, see: null),
        ]);
        await _pump(tester, env, port);
        await tester.tap(find.text('NoModel').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('NoModel for your agent'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Close').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(await env.settings.getString(kPreferredAgentSetting), isNull);
        await tester.scrollUntilVisible(
          find.text('+ OpenAI-compatible').first,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('+ OpenAI-compatible').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Add a service'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Close').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(await env.settings.getString(kPreferredAgentSetting), isNull);
        await _toastGone(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('rule 3/4: own row text, spare reader, fallback switch text', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.settings.setString(kPreferredAgentSetting, 's1');
      await env.settings.setBool(SettingKeys.keyFallback, true);
      final _Keys ks = _Keys()..keys['claude'] = 'Abcd';
      final _Port port = _Port(<OwnServiceView>[
        _svc(id: 's1', name: 'MyBox', ai: 'gpt-4o', see: null),
      ]);
      await _pump(tester, env, port, ks: ks);
      // Rule 3: own row shows texts.
      expect(find.text('MyBox'), findsWidgets);
      expect(find.text('gpt-4o, photos: Claude'), findsOneWidget);
      expect(find.text('Change'), findsWidgets);
      // Rule 4: fallback switch shows with design text.
      expect(find.text('If a key stops working'), findsOneWidget);
      expect(
        find.text('Use another saved key or built in, and tell me'),
        findsOneWidget,
      );
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rule 3: voice own row + also for photos + phone own', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.settings.setString(kPreferredAgentSetting, 's1');
      await env.settings.setString(kVoiceProviderSetting, 's2');
      final _Port port = _Port(<OwnServiceView>[
        _svc(id: 's1', name: 'BoxA', ai: 'm1', see: 'm1'),
        _svc(id: 's2', name: 'BoxV', ai: null, hear: 'hear-m', say: 'phone'),
      ]);
      await _pump(tester, env, port);
      expect(find.text('m1, also for photos'), findsOneWidget);
      expect(find.text("Hears: hear-m, speaks: phone's own"), findsOneWidget);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rule 5: remove resets choices, toast + undo only when unchanged',
      (WidgetTester tester) async {
        final Env env = Env();
        addTearDown(env.close);
        await env.settings.setString(kPreferredAgentSetting, 's1');
        await env.settings.setString(kVoiceProviderSetting, 's1');
        final _Port port = _Port(<OwnServiceView>[
          _svc(
            id: 's1',
            name: 'MyBox',
            ai: 'gpt-4o',
            see: 'gpt-4o',
            hear: 'h1',
            say: 's1m',
          ),
        ]);
        await _pump(tester, env, port);
        await tester.tap(find.text('Change').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Remove this service'), findsOneWidget);
        await _tapRemove(tester);
        expect(port.removeCalls, 1);
        expect(await env.settings.getString(kPreferredAgentSetting), 'builtin');
        expect(await env.settings.getString(kVoiceProviderSetting), 'phone');
        expect(find.text('MyBox removed'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        // Undo restores service and both choices (unchanged).
        await tester.tap(find.text('Undo'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(await env.settings.getString(kPreferredAgentSetting), 's1');
        expect(await env.settings.getString(kVoiceProviderSetting), 's1');
        expect(find.textContaining('secret.example.com'), findsNothing);
        await _toastGone(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rule 5: undo does not restore changed choice; remove failure',
      (WidgetTester tester) async {
        final Env env = Env();
        addTearDown(env.close);
        await env.settings.setString(kPreferredAgentSetting, 's1');
        final _Port port = _Port(<OwnServiceView>[
          _svc(id: 's1', name: 'MyBox', ai: 'gpt-4o', see: 'gpt-4o'),
        ]);
        await _pump(tester, env, port);
        await tester.tap(find.text('Change').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await _tapRemove(tester);
        // User changed choice in the meantime.
        await env.settings.setString(kPreferredAgentSetting, 'claude');
        await tester.tap(find.text('Undo'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(await env.settings.getString(kPreferredAgentSetting), 'claude');

        // Failure case.
        final Env env2 = Env();
        addTearDown(env2.close);
        await env2.settings.setString(kPreferredAgentSetting, 's1');
        final _Port port2 = _Port(<OwnServiceView>[
          _svc(id: 's1', name: 'MyBox', ai: 'gpt-4o', see: 'gpt-4o'),
        ])..removeFails = true;
        await _pump(tester, env2, port2);
        await tester.tap(find.text('Change').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await _tapRemove(tester);
        expect(await env2.settings.getString(kPreferredAgentSetting), 's1');
        expect(
          find.text("Couldn't remove that service. Try again."),
          findsOneWidget,
        );
        await _toastGone(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('rule 1/3/4 dark + 200% 360px no overflow', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.settings.setString(kPreferredAgentSetting, 's1');
      await env.settings.setBool(SettingKeys.keyFallback, true);
      final _Keys ks = _Keys()..keys['openai'] = 'Wxyz';
      final _Port port = _Port(<OwnServiceView>[
        _svc(id: 's1', name: 'MyBox', ai: 'gpt-4o', see: null),
      ]);
      await _pump(
        tester,
        env,
        port,
        ks: ks,
        theme: AuroraThemeData.dark(),
        size: const Size(360, 800),
        textScale: 2.0,
      );
      expect(find.text('MyBox'), findsWidgets);
      expect(find.text('gpt-4o, photos: OpenAI'), findsOneWidget);
      expect(
        find.text('Use another saved key or built in, and tell me'),
        findsOneWidget,
      );
      expect(find.text('+ OpenAI-compatible'), findsWidgets);
      expect(tester.takeException(), isNull);
      await _toastGone(tester);
    });
  });
}
