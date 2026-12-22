import 'dart:convert';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

const String _otherKey = 'OTHERKEY-0123456789abcdef';

Future<({MemorySecretStore secrets, OwnServiceStore own, OwnService service})>
_saveOwn({
  String url = 'https://api.example.com/v1',
  String key = kFakeKey,
  String? ai = 'chat-1',
  String? see = 'vision-1',
  String name = 'Own',
}) async {
  final MemorySecretStore secrets = MemorySecretStore();
  final OwnServiceStore own = OwnServiceStore(secrets);
  final OwnSaveSuccess result = await own.save(
    url: url,
    key: key,
    name: name,
    updateAi: true,
    ai: ai,
    see: see,
  ) as OwnSaveSuccess;
  final OwnService service = (await own.findById(result.service.id))!;
  return (secrets: secrets, own: own, service: service);
}

void _setKey(MemorySecretStore secrets, AiService service, String key) {
  secrets.data[KeyVault.storageKeyFor(service)] = key;
}

RemoteAgent _agent({
  required MemorySecretStore secrets,
  required OwnServiceStore own,
  required Script script,
  AiService? preferred,
  String? ownServiceId,
  bool keyFallback = true,
}) {
  final AiTransport transport = transportFor(script.client);
  return RemoteAgent(
    vault: KeyVault(store: secrets, transport: transport, ownServices: own),
    transport: transport,
    preferred: preferred,
    ownServiceId: ownServiceId,
    keyFallback: keyFallback,
  );
}

void main() {
  group('choosing the own service', () {
    test('the chosen own service answers the request', () async {
      final saved = await _saveOwn();
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
      ).understand(sampleRequest());
      expect(outcome, isA<RemoteAnswered<AiUnderstanding>>());
      final RemoteAnswered<AiUnderstanding> answered =
          outcome as RemoteAnswered<AiUnderstanding>;
      expect(answered.service, AiService.own);
      expect(answered.value.result, isA<AddTask>());
      final http.Request request = script.requests.single;
      expect(
        request.url.toString(),
        'https://api.example.com/v1/chat/completions',
      );
      expect(request.headers['authorization'], 'Bearer $kFakeKey');
    });

    test('an own id without a preferred service also chooses it', () async {
      final saved = await _saveOwn();
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        ownServiceId: saved.service.id,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteAnswered<AiUnderstanding>).service,
        AiService.own,
      );
      expect(script.requests, hasLength(1));
    });

    test('a saved own service that is not chosen is never called', () async {
      final saved = await _saveOwn();
      _setKey(saved.secrets, AiService.claude, kFakeKey);
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('authentication_error', 'Bad key.'),
          status: 401,
        ),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        keyFallback: true,
      ).understand(sampleRequest());
      expect(outcome, isA<RemoteUnavailable<AiUnderstanding>>());
      expect(script.requests, hasLength(1));
      expect(script.requests.single.url.host, 'api.anthropic.com');
    });

    test(
      'a saved own service is never a fallback when no key is saved',
      () async {
        final saved = await _saveOwn();
        final Script script = Script(const <Reply>[]);
        final RemoteOutcome<AiUnderstanding> outcome = await _agent(
          secrets: saved.secrets,
          own: saved.own,
          script: script,
        ).understand(sampleRequest());
        expect(
          (outcome as RemoteUnavailable<AiUnderstanding>).reason,
          RemoteUnavailableReason.noKey,
        );
        expect(script.requests, isEmpty);
      },
    );

    test('a keyed preference ignores a stale own service id', () async {
      final saved = await _saveOwn();
      _setKey(saved.secrets, AiService.claude, kFakeKey);
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.claude, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.claude,
        ownServiceId: saved.service.id,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteAnswered<AiUnderstanding>).service,
        AiService.claude,
      );
      expect(script.requests, hasLength(1));
      expect(script.requests.single.url.host, 'api.anthropic.com');
    });

    test('a chosen id that no longer exists calls nothing', () async {
      final saved = await _saveOwn();
      _setKey(saved.secrets, AiService.claude, kFakeKey);
      final Script missing = Script(const <Reply>[]);
      final RemoteOutcome<AiUnderstanding> gone = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: missing,
        preferred: AiService.own,
        ownServiceId: 'own_missing',
      ).understand(sampleRequest());
      expect(
        (gone as RemoteUnavailable<AiUnderstanding>).reason,
        RemoteUnavailableReason.noKey,
      );
      expect(missing.requests, isEmpty);

      final Script noId = Script(const <Reply>[]);
      final RemoteOutcome<AiUnderstanding> absent = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: noId,
        preferred: AiService.own,
      ).understand(sampleRequest());
      expect(
        (absent as RemoteUnavailable<AiUnderstanding>).reason,
        RemoteUnavailableReason.noKey,
      );
      expect(noId.requests, isEmpty);

      await saved.own.remove(saved.service.id);
      final Script removed = Script(const <Reply>[]);
      final RemoteOutcome<AiUnderstanding> after = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: removed,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
      ).understand(sampleRequest());
      expect(
        (after as RemoteUnavailable<AiUnderstanding>).reason,
        RemoteUnavailableReason.noKey,
      );
      expect(removed.requests, isEmpty);
    });

    test('a chosen own key can fall back to the next saved key', () async {
      final saved = await _saveOwn();
      _setKey(saved.secrets, AiService.claude, _otherKey);
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('authentication_error', 'Bad key.'),
          status: 401,
        ),
        (_) => jsonReply(textBody(AiService.claude, addTaskJson())),
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
        keyFallback: true,
      ).understand(sampleRequest());
      expect(
        (outcome as RemoteAnswered<AiUnderstanding>).service,
        AiService.claude,
      );
      expect(script.requests.map((http.Request r) => r.url.host), <String>[
        'api.example.com',
        'api.anthropic.com',
      ]);
    });
  });

  group('photos with an own service', () {
    test('the see model is used for the chosen own service', () async {
      final saved = await _saveOwn(ai: 'chat-1', see: 'vision-1');
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, foodPhotoJson())),
      ]);
      final RemoteOutcome<PhotoReading> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
      ).readPhoto(sampleJpeg(), PhotoKind.food, today: kToday);
      expect(outcome, isA<RemoteAnswered<PhotoReading>>());
      expect((outcome as RemoteAnswered<PhotoReading>).service, AiService.own);
      expect(outcome.value, isA<PhotoFood>());
      final http.Request request = script.requests.single;
      expect(request.url.host, 'api.example.com');
      final Map<String, Object?> body =
          jsonDecode(request.body) as Map<String, Object?>;
      expect(body['model'], 'vision-1');
    });

    test('without see, keyFallback on uses the next saved key', () async {
      final saved = await _saveOwn(see: null);
      _setKey(saved.secrets, AiService.claude, kFakeKey);
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.claude, foodPhotoJson())),
      ]);
      final RemoteOutcome<PhotoReading> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
        keyFallback: true,
      ).readPhoto(sampleJpeg(), PhotoKind.food, today: kToday);
      expect(
        (outcome as RemoteAnswered<PhotoReading>).service,
        AiService.claude,
      );
      expect(script.requests, hasLength(1));
      expect(script.requests.single.url.host, 'api.anthropic.com');
    });

    test('without see and keyFallback off sends nothing', () async {
      final saved = await _saveOwn(see: null);
      _setKey(saved.secrets, AiService.claude, kFakeKey);
      final Script script = Script(const <Reply>[]);
      final RemoteOutcome<PhotoReading> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
        keyFallback: false,
      ).readPhoto(sampleJpeg(), PhotoKind.food, today: kToday);
      expect(
        (outcome as RemoteUnavailable<PhotoReading>).reason,
        RemoteUnavailableReason.noKey,
      );
      expect(script.requests, isEmpty);
    });

    test('without see and no other saved key sends nothing', () async {
      final saved = await _saveOwn(see: null);
      final Script script = Script(const <Reply>[]);
      final RemoteOutcome<PhotoReading> outcome = await _agent(
        secrets: saved.secrets,
        own: saved.own,
        script: script,
        preferred: AiService.own,
        ownServiceId: saved.service.id,
        keyFallback: true,
      ).readPhoto(sampleJpeg(), PhotoKind.food, today: kToday);
      expect(
        (outcome as RemoteUnavailable<PhotoReading>).reason,
        RemoteUnavailableReason.noKey,
      );
      expect(script.requests, isEmpty);
    });
  });
}
