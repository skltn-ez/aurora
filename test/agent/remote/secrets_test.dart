import 'dart:io';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

/// Every failure path that a provider can take, as a scripted reply.
Map<String, Reply> _failureScripts(AiService service) => <String, Reply>{
  'bad key': (_) => jsonReply(
    errorBody('authentication_error', 'Bad key $kFakeKey'),
    status: 401,
  ),
  'credit': (_) => creditReply(service),
  'rate limit': (_) => jsonReply(
    errorBody('rate_limit_error', kFakeKey),
    status: 429,
    headers: <String, String>{'retry-after': '99'},
  ),
  'server': (_) => jsonReply(errorBody('api_error', kFakeKey), status: 500),
  'bad request': (_) =>
      jsonReply(errorBody('invalid_request_error', kFakeKey), status: 400),
  'refusal': (_) => jsonReply(refusalBody(service)),
  'cut off': (_) => jsonReply(cutOffBody(service)),
  'broken json': (_) => jsonReply(textBody(service, '{"oops": $kFakeKey')),
  'unknown field': (_) => jsonReply(
    textBody(service, '{"action":"none","answer":"","x":"$kFakeKey"}'),
  ),
  'offline': (_) => throw SocketException('no route to $kFakeKey'),
  'timeout': (_) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return jsonReply(textBody(service, addTaskJson()));
  },
  'too large': (_) => http.Response('x' * (3 * 1024 * 1024), 200),
};

void main() {
  test(
    'no error, message, string or URL from any provider contains the key',
    () async {
      final List<String> seen = <String>[];

      for (final AiService service in AiService.values) {
        for (final MapEntry<String, Reply> scenario in _failureScripts(
          service,
        ).entries) {
          final Script script = Script(<Reply>[
            scenario.value,
            scenario.value,
            scenario.value,
          ]);
          final AiTransport transport = transportFor(
            script.client,
            timeout: const Duration(milliseconds: 20),
            maxResponseBytes: 1024 * 1024,
          );
          final AiProvider provider = service == AiService.own
              ? OwnAiProvider(
                  serviceConfig: const OwnService(
                    id: 'own_test',
                    name: 'Test',
                    url: 'https://api.example.com/v1',
                    key: kFakeKey,
                    ai: 'test-model',
                    see: 'test-vision',
                  ),
                  transport: transport,
                )
              : providerFor(service, kFakeKey, transport);
          try {
            await provider.understand(
              sampleRequest(),
              quality: AnswerQuality.mid,
            );
            fail('${service.name} ${scenario.key} should have failed');
          } on AiError catch (e) {
            seen
              ..add('$e')
              ..add(e.userMessage);
          }
          seen.add(provider.toString());
          for (final http.Request request in script.requests) {
            seen.add(request.url.toString());
          }
        }
      }

      // Outcomes the caller sees.
      final MemorySecretStore store = MemorySecretStore();
      final MemorySecretStore secrets = store
        ..data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
      final Script script = Script(<Reply>[
        (_) =>
            jsonReply(errorBody('authentication_error', kFakeKey), status: 401),
      ]);
      final AiTransport transport = transportFor(script.client);
      final RemoteAgent agent = RemoteAgent(
        vault: KeyVault(store: secrets, transport: transport),
        transport: transport,
      );
      final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
        sampleRequest(),
      );
      seen.add('$outcome');
      seen.add((outcome as RemoteUnavailable<AiUnderstanding>).message);

      // Key-vault errors.
      final KeyVault vault = KeyVault(
        store: MemorySecretStore(),
        transport: transport,
      );
      try {
        await vault.save(AiService.claude, '$kFakeKey with a space');
      } on AiError catch (e) {
        seen
          ..add('$e')
          ..add(e.userMessage);
      }

      for (final String text in seen) {
        expect(
          text,
          isNot(contains(kFakeKey)),
          reason: 'key leaked into: $text',
        );
        expect(
          text,
          isNot(contains('FAKEKEY')),
          reason: 'key fragment leaked into: $text',
        );
      }
      expect(seen, isNotEmpty);
    },
  );

  test('a key is never sent in a URL, even on success', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(AiService.gemini, addTaskJson())),
    ]);
    await providerFor(
      AiService.gemini,
      kFakeKey,
      transportFor(script.client),
    ).understand(sampleRequest(), quality: AnswerQuality.mid);
    final http.Request sent = script.requests.single;
    expect(sent.url.query, isNot(contains(kFakeKey)));
    expect(sent.headers['x-goog-api-key'], kFakeKey);
  });

  test('HTTP links are refused, so keys never travel unencrypted', () async {
    final Script script = Script(const <Reply>[]);
    final AiTransport transport = transportFor(script.client);
    await expectLater(
      transport.send(
        service: AiService.claude,
        method: 'GET',
        uri: Uri.parse('http://api.anthropic.com/v1/models'),
        headers: const <String, String>{'x-api-key': kFakeKey},
      ),
      throwsA(
        isA<AiError>().having(
          (AiError e) => e.kind,
          'kind',
          AiErrorKind.badRequest,
        ),
      ),
    );
    expect(script.requests, isEmpty);
  });

  test('the photo bytes sent contain no key', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(AiService.openai, foodPhotoJson())),
    ]);
    final Uint8List photo = sampleJpeg();
    await providerFor(
      AiService.openai,
      kFakeKey,
      transportFor(script.client),
    ).readPhoto(
      preparePhoto(photo),
      PhotoKind.food,
      quality: AnswerQuality.mid,
      today: kToday,
      currency: 'Rs',
    );
    expect(script.requests.single.body, isNot(contains(kFakeKey)));
  });
}
