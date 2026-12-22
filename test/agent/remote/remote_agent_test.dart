import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const String _otherKey = 'OTHERKEY-0123456789abcdef';

RemoteAgent agentFor(
  Script script, {
  AnswerQuality quality = AnswerQuality.mid,
  bool keyFallback = true,
  AiService? preferred,
  MemorySecretStore? store,
}) {
  final MemorySecretStore secrets = store ?? MemorySecretStore();
  final AiTransport transport = transportFor(script.client);
  return RemoteAgent(
    vault: KeyVault(store: secrets, transport: transport),
    transport: transport,
    quality: quality,
    keyFallback: keyFallback,
    preferred: preferred,
  );
}

Future<MemorySecretStore> storeWith(Map<AiService, String> keys) async {
  final MemorySecretStore store = MemorySecretStore();
  for (final MapEntry<AiService, String> entry in keys.entries) {
    store.data[KeyVault.storageKeyFor(entry.key)] = entry.value;
  }
  return store;
}

void main() {
  group('choosing a provider', () {
    test(
      'no saved key gives a typed noKey outcome and no network call',
      () async {
        final Script script = Script(const <Reply>[]);
        final RemoteOutcome<AiUnderstanding> outcome = await agentFor(script)
            .understand(sampleRequest());
        expect(outcome, isA<RemoteUnavailable<AiUnderstanding>>());
        expect(
          (outcome as RemoteUnavailable<AiUnderstanding>).reason,
          RemoteUnavailableReason.noKey,
        );
        expect(script.requests, isEmpty);
      },
    );

    test('the answer names the service that gave it', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.openai: kFakeKey,
      });
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.openai, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      expect(outcome, isA<RemoteAnswered<AiUnderstanding>>());
      final RemoteAnswered<AiUnderstanding> answered =
          outcome as RemoteAnswered<AiUnderstanding>;
      expect(answered.service, AiService.openai);
      expect(answered.value.result, isA<AddTask>());
    });

    test('one request can return several actions', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
      });
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          textBody(
            AiService.claude,
            understandJson(<Map<String, Object?>>[
              actionBody(),
              actionBody(action: 'undo_last'),
            ]),
          ),
        ),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      final AiUnderstanding value =
          (outcome as RemoteAnswered<AiUnderstanding>).value;
      expect(value.result, isA<Several>());
      expect((value.result! as Several).results, hasLength(2));
    });

    test(
      'the preferred provider is tried first when its key is saved',
      () async {
        final MemorySecretStore store = await storeWith(<AiService, String>{
          AiService.claude: kFakeKey,
          AiService.gemini: _otherKey,
        });
        final RemoteAgent agent = agentFor(
          Script(const <Reply>[]),
          store: store,
          preferred: AiService.gemini,
        );
        expect(await agent.order(), <AiService>[
          AiService.gemini,
          AiService.claude,
        ]);
      },
    );
  });

  group('fallback between saved keys', () {
    test(
      'a bad key falls back to the next saved key, in fixed order',
      () async {
        final MemorySecretStore store = await storeWith(<AiService, String>{
          AiService.claude: kFakeKey,
          AiService.openai: _otherKey,
        });
        final Script script = Script(<Reply>[
          (_) =>
              jsonReply(errorBody('authentication_error', 'Bad.'), status: 401),
          (_) => jsonReply(textBody(AiService.openai, addTaskJson())),
        ]);
        final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
          script,
          store: store,
        ).understand(sampleRequest());
        expect(
          (outcome as RemoteAnswered<AiUnderstanding>).service,
          AiService.openai,
        );
        expect(script.requests.map((r) => r.url.host), <String>[
          'api.anthropic.com',
          'api.openai.com',
        ]);
      },
    );

    test('out of credit and rate limit also fall back', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.gemini: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) => creditReply(AiService.claude),
        (_) => jsonReply(textBody(AiService.gemini, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteAnswered<AiUnderstanding>).service,
        AiService.gemini,
      );
    });

    test('with key fallback off, only the first key is tried', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.openai: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) =>
            jsonReply(errorBody('authentication_error', 'Bad.'), status: 401),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
        keyFallback: false,
      ).understand(sampleRequest());
      expect(outcome, isA<RemoteUnavailable<AiUnderstanding>>());
      expect(script.requests, hasLength(1));
    });

    test('when every saved key fails, the outcome says so', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.openai: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) =>
            jsonReply(errorBody('authentication_error', 'Bad.'), status: 401),
        (_) =>
            jsonReply(errorBody('authentication_error', 'Bad.'), status: 401),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      final RemoteUnavailable<AiUnderstanding> unavailable =
          outcome as RemoteUnavailable<AiUnderstanding>;
      expect(unavailable.reason, RemoteUnavailableReason.allKeysFailed);
      expect(unavailable.message, isNot(contains(kFakeKey)));
    });

    test('a refusal is never retried with another key', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.openai: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) => jsonReply(refusalBody(AiService.claude)),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      expect(outcome, isA<RemoteRefused<AiUnderstanding>>());
      expect(script.requests, hasLength(1));
    });

    test('a cut-off answer is not retried with another key', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.openai: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) => jsonReply(cutOffBody(AiService.claude)),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteUnavailable<AiUnderstanding>).reason,
        RemoteUnavailableReason.failed,
      );
      expect(script.requests, hasLength(1));
    });
  });

  group('offline, timeout and cancel', () {
    test('offline gives a typed offline outcome and stops at once', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
        AiService.openai: _otherKey,
      });
      final Script script = Script(<Reply>[
        (_) => throw const SocketException('no route'),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteUnavailable<AiUnderstanding>).reason,
        RemoteUnavailableReason.offline,
      );
      expect(script.requests, hasLength(1));
    });

    test('cancel before the call returns a cancelled outcome', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
      });
      final AiCancelToken token = AiCancelToken()..cancel();
      final Script script = Script(const <Reply>[]);
      final RemoteOutcome<AiUnderstanding> outcome = await agentFor(
        script,
        store: store,
      ).understand(sampleRequest(), cancel: token);
      expect(outcome, isA<RemoteCancelled<AiUnderstanding>>());
      expect(script.requests, isEmpty);
    });

    test('cancel during a call returns a cancelled outcome', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
      });
      final Script script = Script(<Reply>[
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return jsonReply(textBody(AiService.claude, addTaskJson()));
        },
      ]);
      final AiCancelToken token = AiCancelToken();
      final Future<RemoteOutcome<AiUnderstanding>> pending = agentFor(
        script,
        store: store,
      ).understand(sampleRequest(), cancel: token);
      Future<void>.delayed(const Duration(milliseconds: 5), token.cancel);
      expect(await pending, isA<RemoteCancelled<AiUnderstanding>>());
    });
  });

  group('photos', () {
    test('a photo is prepared and read through the agent', () async {
      final MemorySecretStore store = await storeWith(<AiService, String>{
        AiService.claude: kFakeKey,
      });
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.claude, foodPhotoJson())),
      ]);
      final RemoteOutcome<PhotoReading> outcome =
          await agentFor(script, store: store).readPhoto(
            sampleJpeg(width: 3000, height: 1000),
            PhotoKind.food,
            today: kToday,
          );
      expect(outcome, isA<RemoteAnswered<PhotoReading>>());
      expect((outcome as RemoteAnswered<PhotoReading>).value, isA<PhotoFood>());
    });

    test(
      'bytes that are not an image give a failed outcome with no network call',
      () async {
        final MemorySecretStore store = await storeWith(<AiService, String>{
          AiService.claude: kFakeKey,
        });
        final Script script = Script(const <Reply>[]);
        final RemoteOutcome<PhotoReading> outcome =
            await agentFor(script, store: store).readPhoto(
              Uint8List.fromList(<int>[1, 2, 3, 4]),
              PhotoKind.receipt,
              today: kToday,
            );
        expect(
          (outcome as RemoteUnavailable<PhotoReading>).reason,
          RemoteUnavailableReason.failed,
        );
        expect(script.requests, isEmpty);
      },
    );
  });

  group('key vault', () {
    test('save, list, last four and delete', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final KeyVault vault = KeyVault(
        store: secrets,
        transport: transportFor(Script(const <Reply>[]).client),
      );
      await vault.save(AiService.gemini, kFakeKey);
      expect(await vault.saved(), <AiService>{AiService.gemini});
      expect(
        await vault.last4(AiService.gemini),
        kFakeKey.substring(kFakeKey.length - 4),
      );
      expect(secrets.data.keys, <String>['aurora.ai.key.gemini']);
      await vault.delete(AiService.gemini);
      expect(await vault.saved(), isEmpty);
      expect(await vault.last4(AiService.gemini), isNull);
    });

    test('a key with spaces or control characters is refused', () async {
      final KeyVault vault = KeyVault(
        store: MemorySecretStore(),
        transport: transportFor(Script(const <Reply>[]).client),
      );
      for (final String bad in <String>[
        'short',
        'has a space in the key 0123',
        'tab\tinside-0123456789',
      ]) {
        await expectLater(
          vault.save(AiService.claude, bad),
          throwsA(
            isA<AiError>().having(
              (AiError e) => e.kind,
              'kind',
              AiErrorKind.invalidKey,
            ),
          ),
        );
      }
    });

    test('a key that fails its test is not saved', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final Script script = Script(<Reply>[
        (_) =>
            jsonReply(errorBody('authentication_error', 'Bad.'), status: 401),
      ]);
      final KeyVault vault = KeyVault(
        store: secrets,
        transport: transportFor(script.client),
      );
      await expectLater(
        vault.testAndSave(AiService.claude, kFakeKey),
        throwsA(
          isA<AiError>().having(
            (AiError e) => e.kind,
            'kind',
            AiErrorKind.badKey,
          ),
        ),
      );
      expect(secrets.data, isEmpty);
    });

    test('a key that passes its test is saved', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'data': <Object?>[]}),
      ]);
      final KeyVault vault = KeyVault(
        store: secrets,
        transport: transportFor(script.client),
      );
      await vault.testAndSave(AiService.claude, kFakeKey);
      expect(await vault.read(AiService.claude), kFakeKey);
    });
  });
}
