import 'dart:convert';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support.dart';

OwnAiProvider _provider(
  Script script, {
  String? ai = 'chat-1',
  String? see = 'vision-1',
  String key = kFakeKey,
  String url = 'https://api.example.com/v1',
}) => OwnAiProvider(
  serviceConfig: OwnService(
    id: 'own_test',
    name: 'Test',
    url: url,
    key: key,
    ai: ai,
    see: see,
  ),
  transport: transportFor(script.client, slept: <Duration>[]),
);

Map<String, Object?> _bodyOf(http.Request request) =>
    jsonDecode(request.body) as Map<String, Object?>;

Matcher _ownError(AiErrorKind kind) => isA<AiError>()
    .having((AiError e) => e.kind, 'kind', kind)
    .having((AiError e) => e.service, 'service', AiService.own);

void main() {
  group('structured answer modes', () {
    test(
      'json_schema then json_object then plain, only on 400 or 422',
      () async {
        final Script script = Script(<Reply>[
          (_) => jsonReply(
            errorBody('invalid_request_error', 'No json_schema.'),
            status: 400,
          ),
          (_) => jsonReply(
            errorBody('invalid_request_error', 'No json_object.'),
            status: 422,
          ),
          (_) => jsonReply(textBody(AiService.own, addTaskJson())),
          (_) => jsonReply(textBody(AiService.own, addTaskJson())),
        ]);
        final OwnAiProvider provider = _provider(script);
        final AiUnderstanding first = await provider.understand(
          sampleRequest(),
          quality: AnswerQuality.mid,
        );
        expect(first.result, isA<AddTask>());
        expect(provider.structuredMode, OwnStructuredMode.plainInstructions);
        expect(script.requests, hasLength(3));

        final Map<String, Object?> firstBody = _bodyOf(script.requests[0]);
        expect(
          (firstBody['response_format']! as Map<String, Object?>)['type'],
          'json_schema',
        );
        final Map<String, Object?> secondBody = _bodyOf(script.requests[1]);
        expect(
          (secondBody['response_format']! as Map<String, Object?>)['type'],
          'json_object',
        );
        final Map<String, Object?> thirdBody = _bodyOf(script.requests[2]);
        expect(thirdBody.containsKey('response_format'), isFalse);

        final AiUnderstanding second = await provider.understand(
          sampleRequest(),
          quality: AnswerQuality.mid,
        );
        expect(second.result, isA<AddTask>());
        expect(script.requests, hasLength(4));
        expect(
          _bodyOf(script.requests[3]).containsKey('response_format'),
          isFalse,
        );
        expect(
          script.requests.first.url.toString(),
          'https://api.example.com/v1/chat/completions',
        );
        expect(
          script.requests.first.headers['authorization'],
          'Bearer $kFakeKey',
        );
        expect(
          script.requests.first.headers['content-type'],
          contains('application/json'),
        );
      },
    );

    test('a working json_object mode is remembered', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('invalid_request_error', 'No json_schema.'),
          status: 400,
        ),
        (_) => jsonReply(textBody(AiService.own, addTaskJson())),
        (_) => jsonReply(textBody(AiService.own, addTaskJson())),
      ]);
      final OwnAiProvider provider = _provider(script);
      await provider.understand(sampleRequest(), quality: AnswerQuality.high);
      expect(provider.structuredMode, OwnStructuredMode.jsonObject);
      await provider.understand(sampleRequest(), quality: AnswerQuality.high);
      expect(script.requests, hasLength(3));
      expect(
        (_bodyOf(script.requests[1])['response_format']!
            as Map<String, Object?>)['type'],
        'json_object',
      );
      expect(
        (_bodyOf(script.requests[2])['response_format']!
            as Map<String, Object?>)['type'],
        'json_object',
      );
    });

    test('a bad key does not fall back to another structured mode', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          errorBody('authentication_error', 'Bad key.'),
          status: 401,
        ),
      ]);
      final OwnAiProvider provider = _provider(script);
      await expectLater(
        provider.understand(sampleRequest(), quality: AnswerQuality.mid),
        throwsA(_ownError(AiErrorKind.badKey)),
      );
      expect(script.requests, hasLength(1));
      expect(provider.structuredMode, OwnStructuredMode.jsonSchema);
      expect(
        (_bodyOf(script.requests.single)['response_format']!
            as Map<String, Object?>)['type'],
        'json_schema',
      );
    });

    test(
      'a server error does not fall back to another structured mode',
      () async {
        final Script script = Script(<Reply>[
          (_) => jsonReply(errorBody('server_error', 'Oops.'), status: 500),
          (_) => jsonReply(errorBody('server_error', 'Oops.'), status: 500),
        ]);
        final OwnAiProvider provider = _provider(script);
        await expectLater(
          provider.understand(sampleRequest(), quality: AnswerQuality.mid),
          throwsA(_ownError(AiErrorKind.server)),
        );
        expect(script.requests, hasLength(2));
        for (final http.Request request in script.requests) {
          expect(
            (_bodyOf(request)['response_format']!
                as Map<String, Object?>)['type'],
            'json_schema',
          );
        }
        expect(provider.structuredMode, OwnStructuredMode.jsonSchema);
      },
    );
  });

  group('reading answers', () {
    test('an answer inside a markdown json fence is read', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(
          textBody(AiService.own, '```json\n${addTaskJson()}\n```'),
        ),
      ]);
      final AiUnderstanding result = await _provider(script)
          .understand(sampleRequest(), quality: AnswerQuality.mid);
      final AddTask task = result.result! as AddTask;
      expect(task.title, 'Call Sam');
      expect(stripJsonFence('```json\n{"a":1}\n```'), '{"a":1}');
      expect(stripJsonFence('```\n{"a":1}\n```'), '{"a":1}');
      expect(stripJsonFence('```text\n{"a":1}\n```'), '```text\n{"a":1}\n```');
      expect(stripJsonFence('{"a":1}'), '{"a":1}');
    });

    test('content list blocks are joined', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'finish_reason': 'stop',
              'message': <String, Object?>{
                'content': <Object?>[
                  <String, Object?>{'type': 'text', 'text': addTaskJson()},
                ],
              },
            },
          ],
        }),
      ]);
      final AiUnderstanding result = await _provider(script)
          .understand(sampleRequest(), quality: AnswerQuality.mid);
      expect(result.result, isA<AddTask>());
    });

    test('finish reasons and empty content give typed errors', () async {
      final Map<Map<String, Object?>, AiErrorKind> cases =
          <Map<String, Object?>, AiErrorKind>{
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'length',
                  'message': <String, Object?>{'content': 'x'},
                },
              ],
            }: AiErrorKind.cutOff,
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'content_filter',
                  'message': <String, Object?>{'content': ''},
                },
              ],
            }: AiErrorKind.refused,
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'stop',
                  'message': <String, Object?>{'refusal': 'No.'},
                },
              ],
            }: AiErrorKind.refused,
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'stop',
                  'message': <String, Object?>{'content': '   '},
                },
              ],
            }: AiErrorKind.badResponse,
            <String, Object?>{'choices': <Object?>[]}: AiErrorKind.badResponse,
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'weird',
                  'message': <String, Object?>{'content': 'x'},
                },
              ],
            }: AiErrorKind.badResponse,
          };
      for (final MapEntry<Map<String, Object?>, AiErrorKind> c
          in cases.entries) {
        final Script script = Script(<Reply>[(_) => jsonReply(c.key)]);
        await expectLater(
          _provider(script)
              .understand(sampleRequest(), quality: AnswerQuality.mid),
          throwsA(_ownError(c.value)),
        );
        expect(script.requests, hasLength(1));
      }
    });
  });

  group('models and photos', () {
    test('missing models give notConfigured with no network call', () async {
      final Script script = Script(const <Reply>[]);
      await expectLater(
        _provider(
          script,
          ai: null,
        ).understand(sampleRequest(), quality: AnswerQuality.mid),
        throwsA(_ownError(AiErrorKind.notConfigured)),
      );
      await expectLater(
        _provider(script, see: null).readPhoto(
          preparePhoto(sampleJpeg()),
          PhotoKind.food,
          quality: AnswerQuality.mid,
          today: kToday,
          currency: 'Rs',
        ),
        throwsA(_ownError(AiErrorKind.notConfigured)),
      );
      expect(script.requests, isEmpty);
    });

    test('a photo uses the see model and sends an inline jpeg', () async {
      final Script script = Script(<Reply>[
        (_) => jsonReply(textBody(AiService.own, foodPhotoJson())),
      ]);
      final PhotoReading reading = await _provider(script).readPhoto(
        preparePhoto(sampleJpeg()),
        PhotoKind.food,
        quality: AnswerQuality.mid,
        today: kToday,
        currency: 'Rs',
      );
      expect(reading, isA<PhotoFood>());
      final Map<String, Object?> body = _bodyOf(script.requests.single);
      expect(body['model'], 'vision-1');
      final List<Object?> messages = body['messages']! as List<Object?>;
      final List<Object?> content =
          (messages.first! as Map<String, Object?>)['content']!
              as List<Object?>;
      final Map<String, Object?> image = content.last! as Map<String, Object?>;
      final Map<String, Object?> imageUrl =
          image['image_url']! as Map<String, Object?>;
      expect(imageUrl['url'], startsWith('data:image/jpeg;base64,'));
    });
  });
}
