import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/ui/settings/own_service_sheet.dart';
import 'package:aurora/ui/settings/own_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeOwnServicesPort implements OwnServicesPort {
  OwnConnectResult connectResult = const OwnConnectResult(
    status: OwnTestStatus.failed,
  );
  OwnTestStatus answersStatus = OwnTestStatus.works;
  OwnTestStatus photosStatus = OwnTestStatus.works;
  OwnSpeakCheckResult speaksResult = const OwnSpeakCheckResult(
    status: OwnTestStatus.works,
  );
  OwnTestStatus hearsStatus = OwnTestStatus.works;
  OwnSaveResult saveResult = const OwnSaveFailure(OwnTestStatus.failed);

  int connectCalls = 0;
  int checkAnswersCalls = 0;
  int checkPhotosCalls = 0;
  int checkSpeaksCalls = 0;
  int checkHearsCalls = 0;
  int saveCalls = 0;

  Completer<OwnConnectResult>? connectGate;
  Completer<OwnTestStatus>? answersGate;

  String? lastUrl;
  String? lastKey;
  String? lastExistingId;
  String? lastAi;
  String? lastSee;
  String? lastHear;
  String? lastSay;
  String? lastSound;
  bool? lastUpdateAi;
  bool? lastUpdateVoice;

  @override
  Future<List<OwnServiceView>> list() async => const <OwnServiceView>[];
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
  }) async {
    connectCalls++;
    lastUrl = url;
    lastKey = key;
    lastExistingId = existingId;
    if (connectGate != null) return connectGate!.future;
    return connectResult;
  }

  @override
  Future<OwnTestStatus> checkAnswers({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async {
    checkAnswersCalls++;
    lastUrl = url;
    lastKey = key;
    lastExistingId = existingId;
    if (answersGate != null) return answersGate!.future;
    return answersStatus;
  }

  @override
  Future<OwnTestStatus> checkPhotos({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    AiCancelToken? cancel,
  }) async {
    checkPhotosCalls++;
    return photosStatus;
  }

  @override
  Future<OwnSpeakCheckResult> checkSpeaks({
    required String url,
    String? key,
    String? existingId,
    bool clearKey = false,
    required String model,
    String sound = 'alloy',
    AiCancelToken? cancel,
  }) async {
    checkSpeaksCalls++;
    lastSound = sound;
    return speaksResult;
  }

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
  }) async {
    checkHearsCalls++;
    return hearsStatus;
  }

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
  }) async {
    saveCalls++;
    lastUrl = url;
    lastKey = key;
    lastExistingId = id;
    lastAi = ai;
    lastSee = see;
    lastHear = hear;
    lastSay = say;
    lastSound = sound;
    lastUpdateAi = updateAi;
    lastUpdateVoice = updateVoice;
    return saveResult;
  }
}

OwnServiceView _service({
  String id = 's1',
  String name = 'Groq',
  String url = 'https://api.groq.com/openai/v1',
  bool hasKey = true,
  String? keyLast4 = '4f2a',
  List<OwnModel> found = const <OwnModel>[
    OwnModel(id: 'llama-3', kind: OwnModelKind.answers),
    OwnModel(id: 'vision-1', kind: OwnModelKind.answersAndPhotos),
    OwnModel(id: 'whisper-1', kind: OwnModelKind.hears),
    OwnModel(id: 'tts-1', kind: OwnModelKind.speaks),
  ],
  String? ai = 'llama-3',
  String? see,
  String? hear,
  String? say,
  String? sound,
}) {
  return OwnServiceView(
    id: id,
    name: name,
    url: url,
    keyLast4: keyLast4,
    hasKey: hasKey,
    found: found,
    ai: ai,
    see: see,
    hear: hear,
    say: say,
    sound: sound,
  );
}

Widget _app({
  required _FakeOwnServicesPort port,
  required ThemeData theme,
  OwnServiceView? existing,
  bool forVoice = false,
  void Function(OwnServiceView?)? onResult,
}) {
  return ProviderScope(
    overrides: [ownServicesPortProvider.overrideWithValue(port)],
    child: MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Center(
            child: TextButton(
              onPressed: () async {
                final OwnServiceView? r = await showOwnServiceSheet(
                  context,
                  existing: existing,
                  forVoice: forVoice,
                );
                onResult?.call(r);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  group('own service sheet', () {
    testWidgets('an unlocked address says so before it is used', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          port: _FakeOwnServicesPort(),
          theme: AuroraThemeData.light(),
          onResult: (_) {},
        ),
      );
      await _open(tester);
      final Finder address = find.bySemanticsLabel(
        'Address, also called base URL',
      );
      await tester.enterText(address, 'http://192.168.1.20:8080/v1');
      await tester.pump();
      expect(find.textContaining("isn't locked"), findsOneWidget);
      await tester.enterText(address, 'https://192.168.1.20:8080/v1');
      await tester.pump();
      expect(find.textContaining("isn't locked"), findsNothing);
    });

    testWidgets('link step tests connection then shows pick step (AI)', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectResult = const OwnConnectResult(
          status: OwnTestStatus.works,
          url: 'https://api.groq.com/openai/v1',
          name: 'Groq',
          models: <OwnModel>[
            OwnModel(id: 'llama-3', kind: OwnModelKind.answers),
            OwnModel(id: 'vision-1', kind: OwnModelKind.answersAndPhotos),
          ],
        )
        ..saveResult = OwnSaveSuccess(
          _service(name: 'Groq', ai: 'llama-3', see: 'vision-1'),
        );

      OwnServiceView? result;
      await tester.pumpWidget(
        _app(
          port: port,
          theme: AuroraThemeData.light(),
          onResult: (r) => result = r,
        ),
      );
      await _open(tester);

      expect(find.text('Add a service'), findsOneWidget);
      expect(find.text('Test connection'), findsOneWidget);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.groq.com/openai/v1',
      );
      await tester.enterText(
        find.bySemanticsLabel('Key').last,
        'secret-key-1234567890',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(port.connectCalls, 1);
      expect(port.lastKey, 'secret-key-1234567890');
      expect(find.text('Groq for your agent'), findsOneWidget);
      expect(find.text('It answered. I found 2 models.'), findsOneWidget);
      expect(find.text('Model for answers'), findsOneWidget);
      expect(find.text('Model for food and receipt photos'), findsOneWidget);

      await tester.tap(find.text('Use Groq'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(port.checkAnswersCalls, 1);
      expect(port.checkPhotosCalls, 1);
      expect(port.saveCalls, 1);
      expect(port.lastUpdateAi, true);
      expect(port.lastUpdateVoice, false);
      expect(port.lastAi, 'llama-3');
      expect(port.lastSee, 'vision-1');
      expect(result, isNotNull);
    });

    testWidgets('each address error and key error mapping', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort();
      await tester.pumpWidget(_app(port: port, theme: AuroraThemeData.light()));
      await _open(tester);

      // Empty
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      expect(
        find.text(
          'Paste the address first. Your service calls it the base URL.',
        ),
        findsOneWidget,
      );

      // Missing https / bad scheme
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'api.example.com',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      expect(find.text('Start the address with https://'), findsOneWidget);

      // @ in url
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://user@api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      expect(
        find.text('Take out the part before the @ and put the key below.'),
        findsOneWidget,
      );

      // http non-home
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'http://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      expect(
        find.text(
          "Use https:// so nobody can read your key on the way. Plain http is only for a server on your home network.",
        ),
        findsOneWidget,
      );
      expect(port.connectCalls, 0);

      // connect returns errors mapped to fields
      Future<void> expectConnectError(
        OwnTestStatus status,
        String message, {
        bool keyField = false,
      }) async {
        port.connectResult = OwnConnectResult(status: status);
        await tester.enterText(
          find.bySemanticsLabel('Address, also called base URL'),
          'https://api.example.com/v1',
        );
        await tester.tap(find.text('Test connection'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text(message), findsOneWidget);
      }

      await expectConnectError(
        OwnTestStatus.notHttps,
        "Use https:// so nobody can read your key on the way. Plain http is only for a server on your home network.",
      );
      await expectConnectError(
        OwnTestStatus.badAddress,
        "That address doesn't look right. Your service calls it the base URL.",
      );
      await expectConnectError(
        OwnTestStatus.offline,
        'Nothing answered at api.example.com. Check your internet and the address. It often ends in /v1.',
      );
      await expectConnectError(
        OwnTestStatus.needsKey,
        'This service needs a key.',
        keyField: true,
      );
      await expectConnectError(
        OwnTestStatus.badKey,
        'api.example.com answered, but did not accept this key. Copy the whole key and try again.',
        keyField: true,
      );
      await expectConnectError(
        OwnTestStatus.limitReached,
        "This service says you've reached its limit. Try again later.",
      );
      await expectConnectError(
        OwnTestStatus.failed,
        "Couldn't connect. Check the address and try again.",
      );
    });

    testWidgets('failed model check shows error under model and no save', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectResult = const OwnConnectResult(
          status: OwnTestStatus.works,
          url: 'https://api.example.com/v1',
          name: 'Example',
          models: <OwnModel>[
            OwnModel(id: 'bad-model', kind: OwnModelKind.answers),
          ],
        )
        ..answersStatus = OwnTestStatus.noSuchModel;
      await tester.pumpWidget(_app(port: port, theme: AuroraThemeData.light()));
      await _open(tester);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Use Example'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(port.checkAnswersCalls, 1);
      expect(port.saveCalls, 0);
      expect(
        find.text(
          'Example does not have a model called bad-model. Check the name or pick another.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('cancel while testing ignores late answer', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectGate = Completer<OwnConnectResult>();
      await tester.pumpWidget(_app(port: port, theme: AuroraThemeData.light()));
      await _open(tester);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      expect(find.text('Testing it…'), findsOneWidget);

      // Close the sheet while busy.
      await tester.tap(find.bySemanticsLabel('Close').last);
      await tester.pumpAndSettle();
      expect(find.text('Add a service'), findsNothing);

      // Late answer arrives.
      port.connectGate!.complete(
        const OwnConnectResult(
          status: OwnTestStatus.works,
          url: 'https://api.example.com/v1',
          name: 'Late',
          models: <OwnModel>[OwnModel(id: 'm1', kind: OwnModelKind.answers)],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // No crash, no pick step shown.
      expect(find.text('Late for your agent'), findsNothing);
    });

    testWidgets('second tap while busy does nothing', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectGate = Completer<OwnConnectResult>();
      await tester.pumpWidget(_app(port: port, theme: AuroraThemeData.light()));
      await _open(tester);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.tap(find.text('Testing it…'));
      await tester.pump();
      expect(port.connectCalls, 1);
      // finish
      port.connectGate!.complete(
        const OwnConnectResult(status: OwnTestStatus.offline),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('half voice saves phone side as null and skips it', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectResult = const OwnConnectResult(
          status: OwnTestStatus.works,
          url: 'https://api.example.com/v1',
          name: 'Vox',
          models: <OwnModel>[
            OwnModel(id: 'hear-1', kind: OwnModelKind.hears),
            OwnModel(id: 'say-1', kind: OwnModelKind.speaks),
          ],
        )
        ..saveResult = OwnSaveSuccess(
          _service(name: 'Vox', hear: 'hear-1', say: null),
        );
      await tester.pumpWidget(
        _app(port: port, theme: AuroraThemeData.light(), forVoice: true),
      );
      await _open(tester);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Vox for voice'), findsOneWidget);
      // Two "Phone's own" pills (hear row and say row). Tap the last one (say row).
      final Finder phonePills = find.text("Phone's own");
      expect(phonePills, findsNWidgets(2));
      await tester.tap(phonePills.last);
      await tester.pump();
      await tester.tap(find.text('Use Vox'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(port.checkHearsCalls, 1);
      expect(port.checkSpeaksCalls, 0); // skipped because say is phone
      expect(port.saveCalls, 1);
      expect(port.lastUpdateVoice, true);
      expect(port.lastUpdateAi, false);
      expect(port.lastHear, 'hear-1');
      expect(port.lastSay, null);
    });

    testWidgets('200 models shows 8 + search field and keeps chosen one', (
      WidgetTester tester,
    ) async {
      final List<OwnModel> models = <OwnModel>[
        for (int i = 0; i < 200; i++)
          OwnModel(id: 'm$i', kind: OwnModelKind.answers),
      ];
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..connectResult = OwnConnectResult(
          status: OwnTestStatus.works,
          url: 'https://api.example.com/v1',
          name: 'Big',
          models: models,
        )
        ..saveResult = OwnSaveSuccess(_service(name: 'Big'));
      await tester.pumpWidget(_app(port: port, theme: AuroraThemeData.light()));
      await _open(tester);
      await tester.enterText(
        find.bySemanticsLabel('Address, also called base URL'),
        'https://api.example.com/v1',
      );
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.bySemanticsLabel('Search models'), findsWidgets);
      // First 8 are shown (m0..m7) and m0 is selected (first match).
      expect(find.text('m0'), findsOneWidget);
      expect(find.text('m7'), findsOneWidget);
      expect(find.text('m8'), findsNothing);

      // Search for a far model and pick it.
      await tester.enterText(
        find.bySemanticsLabel('Search models').first,
        'm150',
      );
      await tester.pump();
      // The words in the search field, and the model under it.
      expect(find.text('m150'), findsNWidgets(2));
      await tester.tap(find.text('m150').last);
      await tester.pump();
      // Selected model stays visible even if search changes.
      await tester.enterText(
        find.bySemanticsLabel('Search models').first,
        'm199',
      );
      await tester.pump();
      expect(find.text('m150'), findsOneWidget); // chosen one always shown
      expect(find.text('m199'), findsNWidgets(2));
    });

    testWidgets('changing saved service without typing its key again', (
      WidgetTester tester,
    ) async {
      final OwnServiceView existing = _service(
        id: 's1',
        name: 'Groq',
        url: 'https://api.groq.com/openai/v1',
        hasKey: true,
        keyLast4: '4f2a',
        found: const <OwnModel>[
          OwnModel(id: 'llama-3', kind: OwnModelKind.answers),
          OwnModel(id: 'vision-1', kind: OwnModelKind.answersAndPhotos),
        ],
        ai: 'llama-3',
        see: 'vision-1',
      );
      final _FakeOwnServicesPort port = _FakeOwnServicesPort()
        ..saveResult = OwnSaveSuccess(existing);
      await tester.pumpWidget(
        _app(port: port, theme: AuroraThemeData.light(), existing: existing),
      );
      await _open(tester);

      expect(find.text('Groq for your agent'), findsOneWidget);
      expect(find.text('Pick what each part uses.'), findsOneWidget);
      // Key is not shown, but going to Change address or key shows placeholder.
      await tester.tap(find.text('Change address or key'));
      await tester.pumpAndSettle();
      expect(find.text('Change Groq'), findsOneWidget);
      expect(find.bySemanticsLabel('Key'), findsWidgets);
      // Placeholder shows saved key hint - verify by finding the TextField with that hint.
      final TextField keyField = tester.widget<TextField>(
        find.byWidgetPredicate((Widget w) => w is TextField && w.obscureText),
      );
      expect(keyField.decoration?.hintText, 'Saved, ends in 4f2a');
      expect(keyField.obscureText, true);
      expect(keyField.autocorrect, false);
      expect(keyField.enableSuggestions, false);

      // Go back to pick and save without typing key.
      await tester.tap(find.text('Test connection'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // connect called with null key (empty) but existingId.
      expect(port.connectCalls, 1);
      expect(port.lastKey, null);
      expect(port.lastExistingId, 's1');
    });

    testWidgets(
      'light and dark render and 200% text at 360px does not overflow',
      (WidgetTester tester) async {
        Future<void> pumpIt(
          ThemeData theme, {
          double textScale = 1.0,
          Size size = const Size(390, 844),
        }) async {
          final _FakeOwnServicesPort port = _FakeOwnServicesPort()
            ..connectResult = const OwnConnectResult(
              status: OwnTestStatus.works,
              url: 'https://api.example.com/v1',
              name: 'Example',
              models: <OwnModel>[
                OwnModel(id: 'm1', kind: OwnModelKind.answers),
                OwnModel(id: 'm2', kind: OwnModelKind.answersAndPhotos),
              ],
            );
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [ownServicesPortProvider.overrideWithValue(port)],
              child: MaterialApp(
                theme: theme,
                builder: (BuildContext context, Widget? child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: Builder(
                    builder: (BuildContext context) => Center(
                      child: TextButton(
                        onPressed: () =>
                            showOwnServiceSheet(context, forVoice: false),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await _open(tester);
          expect(find.text('Add a service'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.enterText(
            find.bySemanticsLabel('Address, also called base URL'),
            'https://api.example.com/v1',
          );
          await tester.ensureVisible(find.text('Test connection'));
          await tester.pump();
          await tester.tap(find.text('Test connection'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text('Example for your agent'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }

        await pumpIt(AuroraThemeData.light());
        await pumpIt(AuroraThemeData.dark());
        await pumpIt(
          AuroraThemeData.light(),
          textScale: 2.0,
          size: const Size(360, 800),
        );
      },
    );

    testWidgets(
      'unknown kind offered after known and Type a name works with no model list',
      (WidgetTester tester) async {
        final _FakeOwnServicesPort port = _FakeOwnServicesPort()
          ..connectResult = const OwnConnectResult(
            status: OwnTestStatus.works,
            url: 'https://api.example.com/v1',
            name: 'Local',
            models: <OwnModel>[
              OwnModel(id: 'known-ans', kind: OwnModelKind.answers),
              OwnModel(id: 'mystery', kind: OwnModelKind.unknown),
            ],
            hasModelList: false,
          )
          ..saveResult = OwnSaveSuccess(
            _service(name: 'Local', ai: 'typed-model', see: null),
          );
        await tester.pumpWidget(
          _app(port: port, theme: AuroraThemeData.light()),
        );
        await _open(tester);
        await tester.enterText(
          find.bySemanticsLabel('Address, also called base URL'),
          'https://api.example.com/v1',
        );
        await tester.tap(find.text('Test connection'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Both known and unknown are offered (unknown after known). "Type a name" always works.
        expect(find.text('known-ans'), findsOneWidget);
        expect(find.text('mystery'), findsNWidgets(2));
        expect(find.text('Type a name'), findsWidgets);

        // Pick typed for answers.
        await tester.tap(find.text('Type a name').first);
        await tester.pump();
        await tester.enterText(
          find.bySemanticsLabel('Model name'),
          'typed-model',
        );
        await tester.pump();
        // Set photos to Off.
        await tester.tap(find.text('Off'));
        await tester.pump();
        await tester.tap(find.text('Use Local'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(port.checkAnswersCalls, 1);
        expect(port.checkPhotosCalls, 0);
        expect(port.saveCalls, 1);
        expect(port.lastAi, 'typed-model');
        expect(port.lastSee, null);
      },
    );

    Future<void> pickAndUse(
      WidgetTester tester,
      _FakeOwnServicesPort port,
      OwnServiceView existing, {
      bool forVoice = false,
    }) async {
      port.saveResult = OwnSaveSuccess(existing);
      await tester.pumpWidget(
        _app(
          port: port,
          theme: AuroraThemeData.light(),
          existing: existing,
          forVoice: forVoice,
        ),
      );
      await _open(tester);
      await tester.ensureVisible(find.text('Use Groq'));
      await tester.pump();
      await tester.tap(find.text('Use Groq'));
      await tester.pumpAndSettle();
    }

    testWidgets('an answers model that sees also reads the photos', (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort();
      await pickAndUse(tester, port, _service(ai: 'vision-1', see: 'other'));
      expect(port.checkPhotosCalls, 1);
      expect((port.lastAi, port.lastSee), ('vision-1', 'vision-1'));
    });

    testWidgets("a half left to the phone stays the phone's own", (
      WidgetTester tester,
    ) async {
      final _FakeOwnServicesPort port = _FakeOwnServicesPort();
      await pickAndUse(
        tester,
        port,
        _service(hear: 'whisper-1'),
        forVoice: true,
      );
      expect(port.checkSpeaksCalls, 0);
      expect((port.lastHear, port.lastSay), ('whisper-1', null));
    });

    testWidgets('names the other key that reads photos', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ownServicesPortProvider.overrideWithValue(_FakeOwnServicesPort()),
          ],
          child: MaterialApp(
            theme: AuroraThemeData.light(),
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) => TextButton(
                  onPressed: () => showOwnServiceSheet(
                    context,
                    existing: _service(),
                    forVoice: false,
                    otherReader: 'Claude',
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await _open(tester);
      expect(find.text('Use Claude'), findsOneWidget);
      expect(
        find.text('Photos go to Claude, with the key you saved.'),
        findsOneWidget,
      );
    });
  });
}
