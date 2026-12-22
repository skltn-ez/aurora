import 'dart:convert';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

const String _secretHost = 'private-host.example.com';
const String _secretAddress = 'https://private-host.example.com:8443/v1';

final class _RedirectClient extends http.BaseClient {
  final List<http.BaseRequest> requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(<int>[]),
      302,
      headers: <String, String>{
        'location': 'https://evil.example.com/v1/models',
      },
      request: request,
    );
  }

  @override
  void close() {}
}

void main() {
  test('toString and errors never contain the key or address', () async {
    const OwnService service = OwnService(
      id: 'own_test',
      name: 'Mine',
      url: _secretAddress,
      key: kFakeKey,
      ai: 'chat-1',
      see: 'vision-1',
    );
    final OwnServiceView view = service.toView();
    final OwnAddressValid valid =
        parseOwnAddress(_secretAddress) as OwnAddressValid;
    final OwnAddressInvalid invalid =
        parseOwnAddress('http://$_secretHost/v1') as OwnAddressInvalid;
    const OwnConnectResult connect = OwnConnectResult(
      status: OwnTestStatus.works,
      url: _secretAddress,
      name: 'Mine',
    );
    const OwnSpeakCheckResult speak = OwnSpeakCheckResult(
      status: OwnTestStatus.works,
    );
    final OwnSaveSuccess success = OwnSaveSuccess(view);
    const OwnSaveFailure failure = OwnSaveFailure(OwnTestStatus.needsKey);

    final MemorySecretStore secrets = MemorySecretStore();
    final OwnServiceStore store = OwnServiceStore(secrets);
    final OwnSaveSuccess saved = await store.save(
      url: _secretAddress,
      key: kFakeKey,
      name: 'Mine',
    ) as OwnSaveSuccess;
    final RemovedOwnService removed = await store.remove(saved.service.id);

    final Script script = Script(const <Reply>[]);
    final OwnAiProvider provider = OwnAiProvider(
      serviceConfig: service,
      transport: transportFor(script.client),
    );

    final List<String> seen = <String>[
      service.toString(),
      view.toString(),
      valid.toString(),
      invalid.toString(),
      connect.toString(),
      speak.toString(),
      success.toString(),
      failure.toString(),
      removed.toString(),
      provider.toString(),
    ];

    final Script failed = Script(<Reply>[
      (_) => jsonReply(
        errorBody('authentication_error', 'Bad $kFakeKey for $_secretAddress'),
        status: 401,
      ),
    ]);
    final OwnAiProvider failing = OwnAiProvider(
      serviceConfig: service,
      transport: transportFor(failed.client),
    );
    try {
      await failing.understand(sampleRequest(), quality: AnswerQuality.mid);
      fail('the bad key should have thrown');
    } on AiError catch (e) {
      seen
        ..add('$e')
        ..add(e.userMessage);
    }

    try {
      OwnAiProvider(
        serviceConfig: const OwnService(
          id: 'own_bad',
          name: 'Bad',
          url: 'not a url',
          key: kFakeKey,
          ai: 'chat-1',
        ),
        transport: transportFor(script.client),
      );
      fail('the bad address should have thrown');
    } on AiError catch (e) {
      seen
        ..add('$e')
        ..add(e.userMessage);
    }

    for (final String text in seen) {
      expect(text, isNot(contains(kFakeKey)), reason: text);
      expect(text, isNot(contains('FAKEKEY')), reason: text);
      expect(text, isNot(contains(_secretHost)), reason: text);
      expect(text, isNot(contains(_secretAddress)), reason: text);
      expect(text, isNot(contains('private-host')), reason: text);
    }
    expect(seen, isNotEmpty);
  });

  test('no key sends no Authorization header anywhere', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(AiService.own, addTaskJson())),
    ]);
    const OwnService service = OwnService(
      id: 'own_home',
      name: 'Home',
      url: 'http://localhost:11434/v1',
      key: '',
      ai: 'chat-1',
    );
    await OwnAiProvider(
      serviceConfig: service,
      transport: transportFor(script.client),
    ).understand(sampleRequest(), quality: AnswerQuality.mid);
    final http.Request request = script.requests.single;
    expect(
      request.headers.keys.map((String k) => k.toLowerCase()),
      isNot(contains('authorization')),
    );
    expect(request.url.toString(), isNot(contains('Bearer')));
    expect(request.body, isNot(contains('Bearer')));
  });

  test('the key goes only to the saved address, not the URL or body', () async {
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(AiService.own, addTaskJson())),
    ]);
    const OwnService service = OwnService(
      id: 'own_test',
      name: 'Mine',
      url: _secretAddress,
      key: kFakeKey,
      ai: 'chat-1',
    );
    await OwnAiProvider(
      serviceConfig: service,
      transport: transportFor(script.client),
    ).understand(sampleRequest(), quality: AnswerQuality.mid);
    final http.Request request = script.requests.single;
    expect(request.url.host, _secretHost);
    expect(request.url.port, 8443);
    expect(request.url.path, '/v1/chat/completions');
    expect(request.url.toString(), isNot(contains(kFakeKey)));
    expect(request.body, isNot(contains(kFakeKey)));
    expect(request.headers['authorization'], 'Bearer $kFakeKey');
    final Map<String, Object?> body =
        jsonDecode(request.body) as Map<String, Object?>;
    expect(body.containsKey('key'), isFalse);
  });

  test('a redirect is not followed and carries the key nowhere else', () async {
    final _RedirectClient client = _RedirectClient();
    const OwnService service = OwnService(
      id: 'own_test',
      name: 'Mine',
      url: _secretAddress,
      key: kFakeKey,
      ai: 'chat-1',
    );
    await expectLater(
      OwnAiProvider(
        serviceConfig: service,
        transport: AiTransport(client: client),
      ).understand(sampleRequest(), quality: AnswerQuality.mid),
      throwsA(
        isA<AiError>()
            .having((AiError e) => e.kind, 'kind', AiErrorKind.badRequest)
            .having((AiError e) => e.service, 'service', AiService.own),
      ),
    );
    expect(client.requests, hasLength(1));
    expect(client.requests.single.followRedirects, isFalse);
    expect(client.requests.single.url.host, _secretHost);
  });
}
