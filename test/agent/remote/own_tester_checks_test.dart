import 'dart:async';
import 'dart:convert';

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

final class _HangClient extends http.BaseClient {
  http.BaseRequest? lastRequest;
  final Completer<http.StreamedResponse> _gate =
      Completer<http.StreamedResponse>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    lastRequest = request;
    final Future<void>? trigger = request is http.Abortable
        ? request.abortTrigger
        : null;
    trigger?.then((_) {
      if (!_gate.isCompleted) {
        _gate.completeError(http.ClientException('aborted', request.url));
      }
    });
    return _gate.future;
  }

  @override
  void close() {}
}

void main() {
  group('answers, photos, speech and hearing', () {
    test('answers sends one tiny chat request', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, 'OK')),
      ]);
      final OwnTestStatus status = await _testerFor(script).checkAnswers(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        model: 'chat-1',
      );
      expect(status, OwnTestStatus.works);
      final http.Request request = script.requests.single;
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://api.example.com/v1/chat/completions',
      );
      expect(request.headers['Content-Type'], contains('application/json'));
      expect(request.headers['Authorization'], 'Bearer $kFakeKey');
      final Map<String, Object?> body =
          jsonDecode(request.body) as Map<String, Object?>;
      expect(body['model'], 'chat-1');
      expect(body['max_tokens'], 8);
    });

    test('a model that thinks past the tiny limit still works', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'finish_reason': 'length',
              'message': <String, Object?>{'role': 'assistant', 'content': ''},
            },
          ],
        }),
      ]);
      expect(
        await _testerFor(script).checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'thinker',
        ),
        OwnTestStatus.works,
      );
    });

    test('answers without a key sends no Authorization header', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, 'OK')),
      ]);
      final OwnTestStatus status = await _testerFor(script)
          .checkAnswers(url: 'http://localhost:11434/v1', model: 'chat-1');
      expect(status, OwnTestStatus.works);
      expect(
        script.requests.single.headers.keys.map((String k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('empty model or 404/405 gives typed model statuses', () async {
      final Script empty = Script(const <Reply>[]);
      expect(
        await _testerFor(empty).checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: '  ',
        ),
        OwnTestStatus.noSuchModel,
      );
      expect(empty.requests, isEmpty);

      final Script notFound = Script(<Reply>[
        (_) => jsonReply(errorBody('not_found', 'No model.'), status: 404),
      ]);
      expect(
        await _testerFor(notFound).checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'chat-1',
        ),
        OwnTestStatus.noSuchModel,
      );

      final Script modelError = Script(<Reply>[
        (_) => jsonReply(
          errorBody('invalid_request_error', 'Model not found.'),
          status: 400,
        ),
      ]);
      expect(
        await _testerFor(modelError).checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'chat-1',
        ),
        OwnTestStatus.noSuchModel,
      );

      final Script notSupported = Script(<Reply>[
        (_) => jsonReply(errorBody('not_supported', 'No.'), status: 405),
      ]);
      expect(
        await _testerFor(notSupported).checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'chat-1',
        ),
        OwnTestStatus.notSupported,
      );
    });

    test(
      'photos sends the tiny jpeg and maps unsupported to notSupported',
      () async {
        final Script ok = Script(<Reply>[
          (_) => jsonReply(textBody(AiService.own, 'Green, yellow')),
        ]);
        expect(
          await _testerFor(ok).checkPhotos(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'vision-1',
          ),
          OwnTestStatus.works,
        );
        final Map<String, Object?> body =
            jsonDecode(ok.requests.single.body) as Map<String, Object?>;
        expect(body['model'], 'vision-1');
        final List<Object?> messages = body['messages']! as List<Object?>;
        final List<Object?> content =
            (messages.first! as Map<String, Object?>)['content']!
                as List<Object?>;
        final Map<String, Object?> image =
            content.last! as Map<String, Object?>;
        final Map<String, Object?> url =
            image['image_url']! as Map<String, Object?>;
        expect(url['url'], startsWith('data:image/jpeg;base64,'));

        // A model that cannot see still answers something: that is no proof.
        final Script guessing = Script(<Reply>[
          (_) => jsonReply(textBody(AiService.own, 'Blue and white.')),
        ]);
        expect(
          await _testerFor(guessing).checkPhotos(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'chat-1',
          ),
          OwnTestStatus.notSupported,
        );

        final Script unsupported = Script(<Reply>[
          (_) => jsonReply(
            errorBody('invalid_request_error', 'Vision is not supported.'),
            status: 400,
          ),
        ]);
        expect(
          await _testerFor(unsupported).checkPhotos(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'chat-1',
          ),
          OwnTestStatus.notSupported,
        );

        final Script failed = Script(<Reply>[
          (_) => jsonReply(<String, Object?>{'choices': <Object?>[]}),
        ]);
        expect(
          await _testerFor(failed).checkPhotos(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'vision-1',
          ),
          OwnTestStatus.failed,
        );
      },
    );

    test(
      'speaks detects audio and reports empty or unsupported replies',
      () async {
        final List<int> mp3 = <int>[0x49, 0x44, 0x33, 0x04, 0x00];
        final Script ok = Script(<Reply>[
          (_) => http.Response.bytes(
            mp3,
            200,
            headers: <String, String>{'content-type': 'audio/mpeg'},
          ),
        ]);
        final OwnSpeakCheckResult speak = await _testerFor(ok).checkSpeaks(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'tts-1',
        );
        expect(speak.status, OwnTestStatus.works);
        expect(speak.audio, mp3);
        expect(speak.fileExtension, 'mp3');
        final Map<String, Object?> body =
            jsonDecode(ok.requests.single.body) as Map<String, Object?>;
        expect(body['model'], 'tts-1');
        expect(body['voice'], 'alloy');
        expect(ok.requests.single.url.path, '/v1/audio/speech');

        final Script wav = Script(<Reply>[
          (_) => http.Response.bytes(
            <int>[1, 2, 3, 4],
            200,
            headers: <String, String>{'content-type': 'audio/wav'},
          ),
        ]);
        final OwnSpeakCheckResult wavResult = await _testerFor(wav).checkSpeaks(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'tts-1',
        );
        expect(wavResult.fileExtension, 'wav');

        final Script empty = Script(<Reply>[
          (_) => http.Response.bytes(<int>[], 200),
        ]);
        expect(
          (await _testerFor(empty).checkSpeaks(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'tts-1',
          )).status,
          OwnTestStatus.failed,
        );

        final Script unsupported = Script(<Reply>[
          (_) => jsonReply(errorBody('unsupported', 'No.'), status: 501),
        ]);
        expect(
          (await _testerFor(unsupported).checkSpeaks(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            model: 'tts-1',
          )).status,
          OwnTestStatus.notSupported,
        );
      },
    );

    test('hears sends multipart audio and checks the text field', () async {
      final Script ok = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'text': ''}),
      ]);
      final OwnTestStatus status = await _testerFor(ok).checkHears(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        model: 'hear-1',
      );
      expect(status, OwnTestStatus.works);
      final http.Request request = ok.requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/v1/audio/transcriptions');
      expect(request.headers['content-type'], contains('multipart/form-data'));
      expect(request.headers['Authorization'], 'Bearer $kFakeKey');
      final String raw = String.fromCharCodes(request.bodyBytes);
      expect(raw, contains('name="model"'));
      expect(raw, contains('hear-1'));
      expect(raw, contains('filename="check.wav"'));

      final Script missing = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{'ok': true}),
      ]);
      expect(
        await _testerFor(missing).checkHears(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'hear-1',
        ),
        OwnTestStatus.failed,
      );

      final Script unauthorized = Script(<Reply>[
        (_) => jsonReply(errorBody('auth', 'Bad.'), status: 401),
      ]);
      expect(
        await _testerFor(unauthorized)
            .checkHears(url: 'https://api.example.com/v1', model: 'hear-1'),
        OwnTestStatus.needsKey,
      );
    });
  });

  group('cancel and timeout close the request', () {
    test('cancel completes the abort trigger and returns failed', () async {
      final _HangClient client = _HangClient();
      final OwnServiceTester tester = OwnServiceTester(
        transport: AiTransport(client: client),
        store: OwnServiceStore(MemorySecretStore()),
      );
      final AiCancelToken token = AiCancelToken();
      final Future<OwnTestStatus> pending = tester.checkAnswers(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        model: 'chat-1',
        cancel: token,
      );
      await pumpEventQueue();
      expect(client.lastRequest, isA<http.Abortable>());
      final Future<void>? trigger =
          (client.lastRequest! as http.Abortable).abortTrigger;
      expect(trigger, isNotNull);
      token.cancel();
      expect(await pending, OwnTestStatus.failed);
      await expectLater(trigger!, completes);
    });

    test('timeout completes the abort trigger and returns offline', () async {
      final _HangClient client = _HangClient();
      final OwnServiceTester tester = OwnServiceTester(
        transport: AiTransport(
          client: client,
          timeout: const Duration(milliseconds: 30),
        ),
        store: OwnServiceStore(MemorySecretStore()),
      );
      final Future<OwnTestStatus> pending = tester.checkAnswers(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        model: 'chat-1',
      );
      await pumpEventQueue();
      expect(client.lastRequest, isA<http.Abortable>());
      final Future<void>? trigger =
          (client.lastRequest! as http.Abortable).abortTrigger;
      expect(trigger, isNotNull);
      expect(await pending, OwnTestStatus.offline);
      await expectLater(trigger!, completes);
    });
  });
}
