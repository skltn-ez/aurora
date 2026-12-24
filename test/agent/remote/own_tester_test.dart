import 'dart:io';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

OwnServiceTester _testerFor(
  Script script, {
  OwnServiceStore? store,
  Duration timeout = const Duration(seconds: 5),
}) => OwnServiceTester(
  transport: transportFor(script.client, timeout: timeout),
  store: store ?? OwnServiceStore(MemorySecretStore()),
);

final class _CaptureClient extends http.BaseClient {
  _CaptureClient(
    this.status,
    this.body, {
    this.headers = const <String, String>{},
  });

  final int status;
  final List<int> body;
  final Map<String, String> headers;
  final List<http.BaseRequest> requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      status,
      headers: headers,
      request: request,
    );
  }

  @override
  void close() {}
}

void main() {
  group('connect', () {
    test('reads the model list from the saved address', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'chat-1',
              'input_modalities': <Object?>['text'],
            },
          ],
        }),
      ]);
      final OwnConnectResult result = await _testerFor(script)
          .connect(url: 'https://api.example.com/v1', key: kFakeKey);
      expect(result.ok, isTrue);
      expect(result.status, OwnTestStatus.works);
      expect(result.url, 'https://api.example.com/v1');
      expect(result.name, 'Example');
      expect(result.isHome, isFalse);
      expect(result.hasModelList, isTrue);
      expect(result.models.single.id, 'chat-1');
      expect(result.models.single.kind, OwnModelKind.answers);

      final http.Request request = script.requests.single;
      expect(request.method, 'GET');
      expect(request.url.toString(), 'https://api.example.com/v1/models');
      expect(request.headers['Authorization'], 'Bearer $kFakeKey');
      expect(request.url.toString(), isNot(contains(kFakeKey)));
    });

    test('a home server works over http and sends no Authorization', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'data': <Object?>[]}),
      ]);
      final OwnConnectResult result = await _testerFor(script)
          .connect(url: 'http://localhost:11434/v1');
      expect(result.ok, isTrue);
      expect(result.url, 'http://localhost:11434/v1');
      expect(result.name, 'My server');
      expect(result.isHome, isTrue);
      final http.Request request = script.requests.single;
      expect(request.url.toString(), 'http://localhost:11434/v1/models');
      expect(
        request.headers.keys.map((String k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('a key is left out of an unlocked connection', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'data': <Object?>[]}),
      ]);
      await _testerFor(script)
          .connect(url: 'http://192.168.1.20:8080/v1', key: kFakeKey);
      expect(
        script.requests.single.headers.keys.map((String k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('404 and 405 mean no model list, not a failure', () async {
      for (final int status in <int>[404, 405]) {
        final Script script = Script(<Reply>[
          (_) => jsonReply(errorBody('not_found', 'No list.'), status: status),
        ]);
        final OwnConnectResult result = await _testerFor(script)
            .connect(url: 'https://api.example.com/v1', key: kFakeKey);
        expect(result.status, OwnTestStatus.works, reason: '$status');
        expect(result.hasModelList, isFalse, reason: '$status');
        expect(result.models, isEmpty, reason: '$status');
        expect(script.requests, hasLength(1));
      }
    });

    test('bad address and public http send nothing', () async {
      final Script script = Script(const <Reply>[]);
      final OwnServiceTester tester = _testerFor(script);
      expect(
        (await tester.connect(url: 'not a url')).status,
        OwnTestStatus.badAddress,
      );
      expect(
        (await tester.connect(url: 'https://user@host')).status,
        OwnTestStatus.badAddress,
      );
      expect(
        (await tester.connect(url: 'http://api.example.com/v1')).status,
        OwnTestStatus.notHttps,
      );
      expect(
        (await tester.connect(url: 'http://10.evil.com/v1')).status,
        OwnTestStatus.notHttps,
      );
      expect(script.requests, isEmpty);
    });

    test('a changed scheme, host or port without a new key needsKey', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final OwnServiceStore store = OwnServiceStore(secrets);
      final OwnSaveSuccess pub = await store.save(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
      ) as OwnSaveSuccess;
      final OwnSaveSuccess home = await store.save(
        url: 'http://localhost:11434/v1',
        key: kFakeKey,
      ) as OwnSaveSuccess;
      final Script script = Script(const <Reply>[]);
      final OwnServiceTester tester = _testerFor(script, store: store);

      for (final ({String url, String id}) change
          in <({String url, String id})>[
            (url: 'https://other.example.com/v1', id: pub.service.id),
            (url: 'https://api.example.com:8443/v1', id: pub.service.id),
            (url: 'https://localhost:11434/v1', id: home.service.id),
          ]) {
        final OwnConnectResult connect = await tester.connect(
          url: change.url,
          existingId: change.id,
        );
        expect(connect.status, OwnTestStatus.needsKey, reason: change.url);
        final OwnTestStatus answer = await tester.checkAnswers(
          url: change.url,
          existingId: change.id,
          model: 'chat-1',
        );
        expect(answer, OwnTestStatus.needsKey, reason: change.url);
      }
      expect(script.requests, isEmpty);
    });

    test('status failures become typed results', () async {
      final List<
        ({
          int status,
          String type,
          String message,
          bool hasKey,
          OwnTestStatus expected,
        })
      >
      cases =
          <
            ({
              int status,
              String type,
              String message,
              bool hasKey,
              OwnTestStatus expected,
            })
          >[
            (
              status: 401,
              type: 'authentication_error',
              message: 'Bad key.',
              hasKey: true,
              expected: OwnTestStatus.badKey,
            ),
            (
              status: 403,
              type: 'permission_error',
              message: 'No.',
              hasKey: true,
              expected: OwnTestStatus.badKey,
            ),
            (
              status: 401,
              type: 'authentication_error',
              message: 'Need a key.',
              hasKey: false,
              expected: OwnTestStatus.needsKey,
            ),
            (
              status: 402,
              type: 'billing_error',
              message: 'Pay.',
              hasKey: true,
              expected: OwnTestStatus.limitReached,
            ),
            (
              status: 429,
              type: 'rate_limit_error',
              message: 'Slow down.',
              hasKey: true,
              expected: OwnTestStatus.limitReached,
            ),
            (
              status: 400,
              type: 'invalid_request_error',
              message: 'Quota exceeded.',
              hasKey: true,
              expected: OwnTestStatus.limitReached,
            ),
            (
              status: 400,
              type: 'invalid_request_error',
              message: 'Bad api key.',
              hasKey: true,
              expected: OwnTestStatus.badKey,
            ),
            (
              status: 400,
              type: 'invalid_request_error',
              message: 'Bad api key.',
              hasKey: false,
              expected: OwnTestStatus.needsKey,
            ),
            (
              status: 500,
              type: 'server_error',
              message: 'Oops.',
              hasKey: true,
              expected: OwnTestStatus.failed,
            ),
          ];
      for (final c in cases) {
        final Script script = Script(<Reply>[
          (_) => jsonReply(errorBody(c.type, c.message), status: c.status),
        ]);
        final OwnConnectResult result = await _testerFor(script).connect(
          url: 'https://api.example.com/v1',
          key: c.hasKey ? kFakeKey : null,
        );
        expect(result.status, c.expected, reason: '${c.status} ${c.message}');
        expect(script.requests, hasLength(1));
      }
    });

    test('broken model list, offline and redirect are failures', () async {
      final Script broken = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'data': 'nope'}),
      ]);
      expect(
        (await _testerFor(
          broken,
        ).connect(url: 'https://api.example.com/v1', key: kFakeKey)).status,
        OwnTestStatus.failed,
      );

      final Script offline = Script(<Reply>[
        (_) => throw const SocketException('no route'),
      ]);
      expect(
        (await _testerFor(
          offline,
        ).connect(url: 'https://api.example.com/v1', key: kFakeKey)).status,
        OwnTestStatus.offline,
      );

      final _CaptureClient client = _CaptureClient(
        302,
        <int>[],
        headers: <String, String>{
          'location': 'https://evil.example.com/v2/models',
        },
      );
      final OwnServiceTester tester = OwnServiceTester(
        transport: AiTransport(client: client),
        store: OwnServiceStore(MemorySecretStore()),
      );
      final OwnConnectResult redirected = await tester.connect(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
      );
      expect(redirected.status, OwnTestStatus.failed);
      expect(client.requests, hasLength(1));
      expect(client.requests.single.followRedirects, isFalse);
      expect(client.requests.single.url.host, 'api.example.com');
    });
  });
}
