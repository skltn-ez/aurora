import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/keyed_services.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

const _key = 'svc-key-0123456789abcdef';
const _audio = <int>[1, 2, 3, 4];

void main() {
  group('OpenAiVoiceService', () {
    test('transcribe posts multipart to /v1/audio/transcriptions', () async {
      final client = FakeHttpClient(
        (_) => jsonResponse(const {
          'text': 'buy milk',
          'languages': ['en'],
        }),
      );
      final text = await OpenAiVoiceService().transcribe(
        client: client,
        apiKey: _key,
        audio: Uint8List.fromList(_audio),
        fileName: 'recording.wav',
      );

      expect(text, 'buy milk');
      final request = client.requests.single as http.MultipartRequest;
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://api.openai.com/v1/audio/transcriptions',
      );
      expect(request.url.toString(), isNot(contains(_key)));
      expect(request.headers['Authorization'], 'Bearer $_key');
      expect(request.fields['model'], 'gpt-transcribe');
      expect(request.fields['response_format'], 'json');
      expect(request.files.single.field, 'file');
      expect(request.files.single.filename, 'recording.wav');
      // MediaType has no value equality, so compare the type it names.
      expect(request.files.single.contentType.mimeType, 'audio/wav');
    });

    test('speak posts json to /v1/audio/speech', () async {
      final client = FakeHttpClient(
        (_) => streamResponse(200, const [9, 9, 9]),
      );
      final audio = await OpenAiVoiceService().speak(
        client: client,
        apiKey: _key,
        text: 'hello',
      );

      expect(audio.fileExtension, 'mp3');
      expect(audio.bytes, const [9, 9, 9]);
      final request = client.requests.single as http.Request;
      expect(request.url.toString(), 'https://api.openai.com/v1/audio/speech');
      expect(request.headers['Authorization'], 'Bearer $_key');
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['model'], 'gpt-4o-mini-tts');
      expect(body['voice'], 'alloy');
      expect(body['input'], 'hello');
    });

    test('speak asks once more for wav when mp3 is refused', () async {
      final client = FakeHttpClient((http.BaseRequest request) {
        final body = jsonDecode((request as http.Request).body) as Map;
        return body['response_format'] == 'wav'
            ? streamResponse(200, const [7])
            : streamResponse(400, const []);
      });
      final audio = await OpenAiVoiceService().speak(
        client: client,
        apiKey: _key,
        text: 'hello',
      );
      expect(audio.fileExtension, 'wav');
      expect(audio.bytes, const [7]);
      expect(client.requests, hasLength(2));
    });

    test('speak does not ask again when the key is refused', () async {
      final client = FakeHttpClient((_) => streamResponse(401, const []));
      await expectLater(
        OpenAiVoiceService().speak(client: client, apiKey: _key, text: 'hello'),
        throwsA(isA<VoiceCallError>()),
      );
      expect(client.requests, hasLength(1));
    });
  });

  group('ElevenLabsVoiceService', () {
    test('transcribe posts multipart with scribe_v3', () async {
      final client = FakeHttpClient(
        (_) => jsonResponse(const {'text': 'hi there'}),
      );
      final text = await ElevenLabsVoiceService().transcribe(
        client: client,
        apiKey: _key,
        audio: Uint8List.fromList(_audio),
        fileName: 'recording.wav',
      );

      expect(text, 'hi there');
      final request = client.requests.single as http.MultipartRequest;
      expect(
        request.url.toString(),
        'https://api.elevenlabs.io/v1/speech-to-text',
      );
      expect(request.headers['xi-api-key'], _key);
      expect(request.fields['model_id'], 'scribe_v3');
    });

    test('speak picks the first voice then posts text-to-speech', () async {
      final client = FakeHttpClient((request) {
        if (request.method == 'GET') {
          return jsonResponse(const {
            'voices': [
              {'voice_id': 'voice-1', 'name': 'Ada'},
              {'voice_id': 'voice-2', 'name': 'Bob'},
            ],
          });
        }
        return streamResponse(200, const [7, 7]);
      });
      final service = ElevenLabsVoiceService();
      final audio = await service.speak(
        client: client,
        apiKey: _key,
        text: 'hello',
      );

      expect(audio.fileExtension, 'mp3');
      expect(client.requests, hasLength(2));
      final voices = client.requests[0] as http.Request;
      expect(voices.method, 'GET');
      expect(voices.url.toString(), 'https://api.elevenlabs.io/v1/voices');
      expect(voices.headers['xi-api-key'], _key);

      final tts = client.requests[1] as http.Request;
      expect(tts.method, 'POST');
      expect(tts.url.scheme, 'https');
      expect(tts.url.host, 'api.elevenlabs.io');
      expect(tts.url.path, '/v1/text-to-speech/voice-1');
      expect(tts.url.queryParameters['output_format'], 'mp3_44100_128');
      expect(tts.url.toString(), isNot(contains(_key)));
      final body = jsonDecode(tts.body) as Map<String, Object?>;
      expect(body['model_id'], 'eleven_v4_turbo');
      expect(body['text'], 'hello');

      // The voice id is cached: a second speak makes no voices call.
      await service.speak(client: client, apiKey: _key, text: 'again');
      expect(client.requests, hasLength(3));
      expect(
        (client.requests[2] as http.Request).url.path,
        contains('/text-to-speech/voice-1'),
      );
    });
  });

  group('DeepgramVoiceService', () {
    test('transcribe posts raw wav to /v1/listen', () async {
      final client = FakeHttpClient(
        (_) => jsonResponse(const {
          'results': {
            'channels': [
              {
                'alternatives': [
                  {'transcript': 'deepgram words'},
                ],
              },
            ],
          },
        }),
      );
      final text = await DeepgramVoiceService().transcribe(
        client: client,
        apiKey: _key,
        audio: Uint8List.fromList(_audio),
        fileName: 'recording.wav',
      );

      expect(text, 'deepgram words');
      final request = client.requests.single as http.Request;
      expect(request.method, 'POST');
      expect(request.url.scheme, 'https');
      expect(request.url.host, 'api.deepgram.com');
      expect(request.url.path, '/v1/listen');
      expect(request.url.queryParameters['model'], 'nova-3');
      expect(request.url.queryParameters['language'], 'multi');
      expect(request.url.queryParameters['smart_format'], 'true');
      expect(request.url.toString(), isNot(contains(_key)));
      expect(request.headers['Authorization'], 'Token $_key');
      expect(request.headers['Content-Type'], 'audio/wav');
      expect(request.bodyBytes, _audio);
    });

    test('speak posts json to /v1/speak', () async {
      final client = FakeHttpClient(
        (_) => streamResponse(200, const [5, 5, 5]),
      );
      final audio = await DeepgramVoiceService().speak(
        client: client,
        apiKey: _key,
        text: 'hello',
      );

      expect(audio.fileExtension, 'wav');
      final request = client.requests.single as http.Request;
      expect(request.url.scheme, 'https');
      expect(request.url.host, 'api.deepgram.com');
      expect(request.url.path, '/v1/speak');
      expect(request.url.queryParameters['model'], 'aura-2-thalia-en');
      expect(request.url.queryParameters['encoding'], 'linear16');
      expect(request.url.queryParameters['container'], 'wav');
      expect(request.headers['Authorization'], 'Token $_key');
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['text'], 'hello');
    });
  });

  group('errors', () {
    test('401 and 403 are badKey', () async {
      for (final status in [401, 403]) {
        final client = FakeHttpClient((_) => streamResponse(status, const []));
        await expectLater(
          OpenAiVoiceService().transcribe(
            client: client,
            apiKey: _key,
            audio: Uint8List.fromList(_audio),
            fileName: 'recording.wav',
          ),
          throwsA(
            isA<VoiceCallError>().having(
              (e) => e.kind,
              'kind',
              VoiceCallErrorKind.badKey,
            ),
          ),
        );
      }
    });

    test('socket failure is offline and never carries the key', () async {
      final client = FakeHttpClient(
        (_) => throw http.ClientException('cannot connect'),
      );
      await expectLater(
        DeepgramVoiceService().speak(client: client, apiKey: _key, text: 'hi'),
        throwsA(
          isA<VoiceCallError>().having(
            (e) => e.kind,
            'kind',
            VoiceCallErrorKind.offline,
          ),
        ),
      );
      // The error text cannot contain the key.
      try {
        await OpenAiVoiceService().speak(
          client: client,
          apiKey: _key,
          text: 'hi',
        );
        fail('should have thrown');
      } on VoiceCallError catch (e) {
        expect(e.toString(), isNot(contains(_key)));
      }
    });

    test('malformed success body is failed', () async {
      final client = FakeHttpClient(
        (_) => streamResponse(200, utf8.encode('not json')),
      );
      await expectLater(
        ElevenLabsVoiceService().transcribe(
          client: client,
          apiKey: _key,
          audio: Uint8List.fromList(_audio),
          fileName: 'recording.wav',
        ),
        throwsA(
          isA<VoiceCallError>().having(
            (e) => e.kind,
            'kind',
            VoiceCallErrorKind.failed,
          ),
        ),
      );
    });

    test('keyedServiceFor maps each service and rejects phone', () {
      expect(keyedServiceFor(VoiceService.openai).service, VoiceService.openai);
      expect(keyedServiceFor(VoiceService.eleven).service, VoiceService.eleven);
      expect(
        keyedServiceFor(VoiceService.deepgram).service,
        VoiceService.deepgram,
      );
      expect(() => keyedServiceFor(VoiceService.phone), throwsArgumentError);
    });
  });
}
