import 'dart:async';
import 'dart:convert';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

const String _secondKey = 'SECONDKEY-abcdef0123456789';
const String _tooLong = 'The AI service took too long to answer.';

RemoteAgent _agent(
  http.Client client, {
  Duration timeout = const Duration(seconds: 5),
  bool keyFallback = true,
  List<Duration>? slept,
}) {
  final MemorySecretStore store = MemorySecretStore();
  store.data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
  store.data[KeyVault.storageKeyFor(AiService.openai)] = _secondKey;
  final AiTransport transport = transportFor(
    client,
    timeout: timeout,
    slept: slept,
  );
  return RemoteAgent(
    vault: KeyVault(store: store, transport: transport),
    transport: transport,
    keyFallback: keyFallback,
  );
}

/// The outcome must be a timeout that says the usual sentence.
void _expectTimeout(RemoteOutcome<AiUnderstanding> outcome) {
  expect(outcome, isA<RemoteUnavailable<AiUnderstanding>>());
  final RemoteUnavailable<AiUnderstanding> unavailable =
      outcome as RemoteUnavailable<AiUnderstanding>;
  expect(unavailable.reason, RemoteUnavailableReason.timeout);
  expect(unavailable.message, _tooLong);
}

/// Answers at once, records the request and whether it was aborted.
final class _InstantClient extends http.BaseClient {
  _InstantClient(this.service, this.text);

  final AiService service;
  final String text;
  int sent = 0;
  bool aborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    sent++;
    final Future<void>? trigger = request is http.Abortable
        ? request.abortTrigger
        : null;
    unawaited(trigger?.then((void _) => aborted = true));
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(textBody(service, text)))),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
      request: request,
    );
  }

  @override
  void close() {}
}

/// Never answers until the request is aborted, then records that it was.
final class _HangClient extends http.BaseClient {
  final Completer<void> aborted = Completer<void>();
  int sent = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    sent++;
    final Future<void>? trigger = request is http.Abortable
        ? request.abortTrigger
        : null;
    if (trigger == null) {
      await Completer<void>().future;
    } else {
      await trigger;
      if (!aborted.isCompleted) {
        aborted.complete();
      }
    }
    throw http.RequestAbortedException(request.url);
  }

  @override
  void close() {}
}

void main() {
  group('a time limit for one request', () {
    test(
      'an answer inside the limit is used, and nothing is aborted after',
      () async {
        final _InstantClient client = _InstantClient(
          AiService.claude,
          addTaskJson(),
        );
        final RemoteAgent agent = _agent(client);
        final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
          sampleRequest(),
          limit: const Duration(milliseconds: 40),
        );
        expect(outcome, isA<RemoteAnswered<AiUnderstanding>>());
        expect(
          (outcome as RemoteAnswered<AiUnderstanding>).service,
          AiService.claude,
        );
        // Wait past the limit: a leaked timer must not fire on anything.
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(client.aborted, isFalse);
        expect(client.sent, 1);
      },
    );

    test('a slow service ends at the limit as a timeout', () async {
      final Script script = Script(<Reply>[
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          return jsonReply(textBody(AiService.claude, addTaskJson()));
        },
      ]);
      final RemoteAgent agent = _agent(script.client);
      final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
        sampleRequest(),
        limit: const Duration(milliseconds: 40),
      );
      _expectTimeout(outcome);
    });

    test('the running request is really aborted at the limit', () async {
      final _HangClient client = _HangClient();
      final RemoteAgent agent = _agent(client);
      final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
        sampleRequest(),
        limit: const Duration(milliseconds: 40),
      );
      _expectTimeout(outcome);
      await client.aborted.future.timeout(const Duration(milliseconds: 500));
      expect(client.sent, 1);
    });

    test('first service fails, second is slow: the limit still wins', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('authentication_error', 'bad key'),
          status: 401,
        ),
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          return jsonReply(textBody(AiService.openai, addTaskJson()));
        },
      ]);
      final RemoteAgent agent = _agent(script.client);
      final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
        sampleRequest(),
        limit: const Duration(milliseconds: 60),
      );
      // Not "none of your keys worked": the second key never really answered.
      _expectTimeout(outcome);
      expect(script.requests, hasLength(2));
    });

    test('a long retry wait does not outlive the limit', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('rate_limit_error', 'slow down'),
          status: 429,
          headers: const <String, String>{'retry-after': '5'},
        ),
      ]);
      // The real sleep: only the limit can end this one.
      final AiTransport transport = AiTransport(
        client: script.client,
        timeout: const Duration(seconds: 5),
      );
      final MemorySecretStore store = MemorySecretStore();
      store.data[KeyVault.storageKeyFor(AiService.claude)] = kFakeKey;
      final RemoteAgent agent = RemoteAgent(
        vault: KeyVault(store: store, transport: transport),
        transport: transport,
      );
      final DateTime started = DateTime.now();
      final RemoteOutcome<AiUnderstanding> outcome = await agent.understand(
        sampleRequest(),
        limit: const Duration(milliseconds: 50),
      );
      _expectTimeout(outcome);
      expect(
        DateTime.now().difference(started),
        lessThan(const Duration(milliseconds: 500)),
      );
      expect(script.requests, hasLength(1));
    });

    test('a user cancel is a cancel, not a timeout', () async {
      final _HangClient client = _HangClient();
      final RemoteAgent agent = _agent(client);
      final AiCancelToken token = AiCancelToken();
      final Future<RemoteOutcome<AiUnderstanding>> pending = agent.understand(
        sampleRequest(),
        cancel: token,
        limit: const Duration(milliseconds: 400),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      token.cancel();
      expect(await pending, isA<RemoteCancelled<AiUnderstanding>>());
    });

    test('a cancel shortly before the limit stays a cancel', () async {
      final _HangClient client = _HangClient();
      final RemoteAgent agent = _agent(client);
      final AiCancelToken token = AiCancelToken();
      final Future<RemoteOutcome<AiUnderstanding>> pending = agent.understand(
        sampleRequest(),
        cancel: token,
        limit: const Duration(milliseconds: 200),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      token.cancel();
      expect(await pending, isA<RemoteCancelled<AiUnderstanding>>());
    });

    test('the limit never cancels the callers own token', () async {
      final _HangClient client = _HangClient();
      final RemoteAgent agent = _agent(client);
      final AiCancelToken token = AiCancelToken();
      _expectTimeout(
        await agent.understand(
          sampleRequest(),
          cancel: token,
          limit: const Duration(milliseconds: 40),
        ),
      );
      expect(token.isCancelled, isFalse);
    });

    test('without a limit a slow but valid answer is kept', () async {
      final Script script = Script(<Reply>[
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return jsonReply(textBody(AiService.claude, addTaskJson()));
        },
      ]);
      final RemoteOutcome<AiUnderstanding> outcome = await _agent(script.client)
          .understand(sampleRequest());
      expect(outcome, isA<RemoteAnswered<AiUnderstanding>>());
    });

    test('without a limit a user cancel still cancels', () async {
      final _HangClient client = _HangClient();
      final AiCancelToken token = AiCancelToken();
      final Future<RemoteOutcome<AiUnderstanding>> pending = _agent(client)
          .understand(sampleRequest(), cancel: token);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      token.cancel();
      expect(await pending, isA<RemoteCancelled<AiUnderstanding>>());
    });
  });
}
