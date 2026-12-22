import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../agent/remote/support.dart';

void main() {
  test('Built in never calls a service, even when a key is saved', () async {
    final MemorySecretStore store = MemorySecretStore()
      ..data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
    final Script script = Script(const <Reply>[]);
    final AiTransport transport = transportFor(script.client);
    final RemoteAgent agent = RemoteAgent(
      vault: KeyVault(store: store, transport: transport),
      transport: transport,
      options: () async => const RemoteOptions(builtIn: true),
    );

    final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
      sampleRequest(),
    );

    expect(outcome, isA<RemoteUnavailable<AiUnderstanding>>());
    expect(script.requests, isEmpty);
  });

  test('the chosen agent is read again on every message', () async {
    final MemorySecretStore store = MemorySecretStore()
      ..data[KeyVault.storageKeyFor(AiService.openai)] = kFakeKey
      ..data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
    final Script script = Script(<Reply>[
      (_) => jsonReply(textBody(AiService.openai, addTaskJson())),
      (_) => jsonReply(textBody(AiService.claude, addTaskJson())),
    ]);
    final AiTransport transport = transportFor(script.client);
    AiService choice = AiService.openai;
    int reads = 0;
    final RemoteAgent agent = RemoteAgent(
      vault: KeyVault(store: store, transport: transport),
      transport: transport,
      options: () async {
        reads++;
        return RemoteOptions(preferred: choice);
      },
    );

    await agent.understand(sampleRequest());
    choice = AiService.claude;
    await agent.understand(sampleRequest());

    expect(reads, 2);
    expect(script.requests[0].url.host, 'api.openai.com');
    expect(script.requests[1].url.host, 'api.anthropic.com');
  });

  test('fallback is read on every message', () async {
    final MemorySecretStore store = MemorySecretStore()
      ..data[KeyVault.storageKeyFor(AiService.openai)] = kFakeKey
      ..data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
    final List<String> hosts = <String>[];
    final AiTransport transport = transportFor(
      MockClient((http.Request r) async {
        hosts.add(r.url.host);
        return r.url.host == 'api.anthropic.com'
            ? jsonReply(errorBody('rate_limit_error', 'slow down'), status: 429)
            : jsonReply(textBody(AiService.openai, addTaskJson()));
      }),
    );
    bool fallback = false;
    final RemoteAgent agent = RemoteAgent(
      vault: KeyVault(store: store, transport: transport),
      transport: transport,
      options: () async =>
          RemoteOptions(preferred: AiService.claude, keyFallback: fallback),
    );

    // Fallback off: the rate-limited Claude key is not replaced by OpenAI.
    final RemoteOutcome<AiUnderstanding> first = await agent.understand(
      sampleRequest(),
    );
    expect(first, isA<RemoteUnavailable<AiUnderstanding>>());
    expect(hosts, isNotEmpty);
    expect(hosts.every((h) => h == 'api.anthropic.com'), isTrue);

    // Fallback turned on in Settings: the next message uses OpenAI.
    fallback = true;
    final RemoteOutcome<AiUnderstanding> second = await agent.understand(
      sampleRequest(),
    );
    expect(second, isA<RemoteAnswered<AiUnderstanding>>());
    expect(hosts.last, 'api.openai.com');
  });
}
