import 'dart:async';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

/// A client that records the request and never answers, so a test can cancel
/// while the call is in flight.
final class _HangClient extends http.BaseClient {
  http.BaseRequest? lastRequest;
  final Completer<http.StreamedResponse> _gate =
      Completer<http.StreamedResponse>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    lastRequest = request;
    return _gate.future;
  }

  @override
  void close() {}
}

/// A client whose request is already aborted.
final class _AbortClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future<http.StreamedResponse>.error(
        http.RequestAbortedException(request.url),
      );

  @override
  void close() {}
}

void main() {
  group('retry-after', () {
    test('an HTTP date is waited for like a number of seconds', () async {
      final List<Duration> slept = <Duration>[];
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          <String, Object?>{},
          status: 429,
          headers: <String, String>{
            'retry-after': 'Tue, 22 Dec 2026 12:00:30 GMT',
          },
        ),
        (_) => jsonReply(<String, Object?>{}, status: 200),
      ]);
      final AiTransport transport = transportFor(
        script.client,
        slept: slept,
        clock: () => DateTime.utc(2026, 12, 22, 12),
      );
      final AiResponse response = await transport.send(
        service: AiService.claude,
        method: 'GET',
        uri: Uri.https('api.anthropic.com', '/v1/models'),
        headers: const <String, String>{},
      );
      expect(response.status, 200);
      expect(script.requests, hasLength(2));
      expect(slept, <Duration>[const Duration(seconds: 30)]);
    });

    test('an HTTP date in the past waits zero, not negative', () async {
      final List<Duration> slept = <Duration>[];
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          <String, Object?>{},
          status: 429,
          headers: <String, String>{
            'retry-after': 'Tue, 22 Dec 2026 11:00:00 GMT',
          },
        ),
        (_) => jsonReply(<String, Object?>{}, status: 200),
      ]);
      final AiTransport transport = transportFor(
        script.client,
        slept: slept,
        clock: () => DateTime.utc(2026, 12, 22, 12),
      );
      final AiResponse response = await transport.send(
        service: AiService.claude,
        method: 'GET',
        uri: Uri.https('api.anthropic.com', '/v1/models'),
        headers: const <String, String>{},
      );
      expect(response.status, 200);
      expect(slept, <Duration>[Duration.zero]);
    });

    test('a garbage retry-after falls back to one second', () async {
      final List<Duration> slept = <Duration>[];
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          <String, Object?>{},
          status: 429,
          headers: <String, String>{'retry-after': 'soon'},
        ),
        (_) => jsonReply(<String, Object?>{}, status: 200),
      ]);
      final AiTransport transport = transportFor(script.client, slept: slept);
      await transport.send(
        service: AiService.claude,
        method: 'GET',
        uri: Uri.https('api.anthropic.com', '/v1/models'),
        headers: const <String, String>{},
      );
      expect(slept, <Duration>[const Duration(seconds: 1)]);
    });
  });

  group('cancelling closes the connection', () {
    test('the request is abortable and its trigger fires on cancel', () async {
      final _HangClient client = _HangClient();
      final AiTransport transport = AiTransport(client: client);
      final AiCancelToken token = AiCancelToken();
      final Future<AiResponse> pending = transport.send(
        service: AiService.claude,
        method: 'POST',
        uri: Uri.https('api.anthropic.com', '/v1/messages'),
        headers: const <String, String>{},
        body: '{}',
        cancel: token,
      );
      await pumpEventQueue();
      expect(client.lastRequest, isA<http.Abortable>());
      final Future<void>? trigger =
          (client.lastRequest! as http.Abortable).abortTrigger;
      expect(trigger, isNotNull);

      token.cancel();
      await expectLater(
        pending,
        throwsA(
          isA<AiError>().having(
            (AiError e) => e.kind,
            'kind',
            AiErrorKind.cancelled,
          ),
        ),
      );
      await expectLater(trigger!, completes);
    });

    test('an aborted request reports cancelled, not offline', () async {
      final AiTransport transport = AiTransport(client: _AbortClient());
      await expectLater(
        transport.send(
          service: AiService.claude,
          method: 'POST',
          uri: Uri.https('api.anthropic.com', '/v1/messages'),
          headers: const <String, String>{},
          body: '{}',
        ),
        throwsA(
          isA<AiError>().having(
            (AiError e) => e.kind,
            'kind',
            AiErrorKind.cancelled,
          ),
        ),
      );
    });
  });
}
