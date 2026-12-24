import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/own_voice_service.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

const _key = 'own-key-0123456789abcdef';
const _audio = <int>[1, 2, 3, 4];

OwnVoiceEndpoint _home({
  String base = 'http://192.168.1.20:8080/v1',
  String? hear = 'whisper-1',
  String? say = 'tts-1',
  String? sound = 'nova',
}) => OwnVoiceEndpoint(
  base: Uri.parse(base),
  name: 'My server',
  hear: hear,
  say: say,
  sound: sound,
);

Future<VoiceCallError> _errorOf(Future<Object?> call) async {
  try {
    await call;
  } on VoiceCallError catch (e) {
    return e;
  }
  fail('expected a VoiceCallError');
}

void main() {
  group('OwnVoiceService', () {
    test('transcribe posts to the saved address with the hear model', () async {
      final client = FakeHttpClient(
        (_) => jsonResponse(const {'text': 'add milk'}),
      );
      final text =
          await OwnVoiceService(_home(base: 'https://my-server.example/v1'))
              .transcribe(
                client: client,
                apiKey: _key,
                audio: Uint8List.fromList(_audio),
                fileName: 'recording.wav',
              );

      expect(text, 'add milk');
      final request = client.requests.single as http.MultipartRequest;
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://my-server.example/v1/audio/transcriptions',
      );
      expect(request.url.toString(), isNot(contains(_key)));
      expect(request.headers['Authorization'], 'Bearer $_key');
      expect(request.fields['model'], 'whisper-1');
      expect(request.fields['response_format'], 'json');
      expect(request.files.single.filename, 'recording.wav');
    });

    test(
      'speak posts json to /audio/speech with the say model and sound',
      () async {
        final client = FakeHttpClient(
          (_) => streamResponse(200, const [9, 9, 9]),
        );
        final audio = await OwnVoiceService(
          _home(base: 'https://my-server.example/v1'),
        ).speak(client: client, apiKey: _key, text: 'hello');

        expect(audio.fileExtension, 'mp3');
        expect(audio.bytes, const [9, 9, 9]);
        final request = client.requests.single as http.Request;
        expect(
          request.url.toString(),
          'https://my-server.example/v1/audio/speech',
        );
        expect(request.headers['Authorization'], 'Bearer $_key');
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['model'], 'tts-1');
        expect(body['voice'], 'nova');
        expect(body['input'], 'hello');
      },
    );

    test('the key is left out of an unlocked connection', () async {
      final client = FakeHttpClient((_) => streamResponse(200, const [1]));
      await OwnVoiceService(_home())
          .speak(client: client, apiKey: _key, text: 'hi');
      expect(
        client.requests.single.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('speak uses alloy when no sound is saved', () async {
      final client = FakeHttpClient((_) => streamResponse(200, const [1]));
      await OwnVoiceService(_home(sound: null))
          .speak(client: client, apiKey: _key, text: 'hi');
      final body = jsonDecode(
        (client.requests.single as http.Request).body,
      ) as Map<String, Object?>;
      expect(body['voice'], 'alloy');
    });

    test('without a key no Authorization header is sent', () async {
      final client = FakeHttpClient((_) => jsonResponse(const {'text': 'hi'}));
      await OwnVoiceService(_home()).transcribe(
        client: client,
        apiKey: '',
        audio: Uint8List.fromList(_audio),
        fileName: 'recording.wav',
      );
      final request = client.requests.single;
      expect(request.headers.containsKey('Authorization'), isFalse);
    });

    test(
      'a public https address is allowed when it is the saved one',
      () async {
        final client = FakeHttpClient(
          (_) => jsonResponse(const {'text': 'ok'}),
        );
        await OwnVoiceService(_home(base: 'https://ai.example.org/v1'))
            .transcribe(
              client: client,
              apiKey: _key,
              audio: Uint8List.fromList(_audio),
              fileName: 'recording.wav',
            );
        expect(
          client.requests.single.url.toString(),
          'https://ai.example.org/v1/audio/transcriptions',
        );
      },
    );

    test('plain http to a public host sends nothing', () async {
      final client = FakeHttpClient(
        (_) => jsonResponse(const {'text': 'never'}),
      );
      final service = OwnVoiceService(_home(base: 'http://example.com/v1'));

      final heard = await _errorOf(
        service.transcribe(
          client: client,
          apiKey: _key,
          audio: Uint8List.fromList(_audio),
          fileName: 'recording.wav',
        ),
      );
      final spoke = await _errorOf(
        service.speak(client: client, apiKey: _key, text: 'hi'),
      );

      expect(heard.kind, VoiceCallErrorKind.failed);
      expect(spoke.kind, VoiceCallErrorKind.failed);
      expect(client.requests, isEmpty);
    });

    test('a missing hear or say model never calls the server', () async {
      final client = FakeHttpClient((_) => streamResponse(200, const [1]));
      final noHear = await _errorOf(
        OwnVoiceService(_home(hear: null)).transcribe(
          client: client,
          apiKey: _key,
          audio: Uint8List.fromList(_audio),
          fileName: 'recording.wav',
        ),
      );
      final noSay = await _errorOf(
        OwnVoiceService(_home(say: null))
            .speak(client: client, apiKey: _key, text: 'hi'),
      );
      expect(noHear.kind, VoiceCallErrorKind.failed);
      expect(noSay.kind, VoiceCallErrorKind.failed);
      expect(client.requests, isEmpty);
    });

    test('a 401 is badKey and the error never carries the key', () async {
      final client = FakeHttpClient((_) => streamResponse(401, const []));
      final error = await _errorOf(
        OwnVoiceService(_home()).speak(client: client, apiKey: _key, text: 'x'),
      );
      expect(error.kind, VoiceCallErrorKind.badKey);
      expect(error.toString(), isNot(contains(_key)));
    });

    test('a socket failure is offline and carries no key', () async {
      final client = FakeHttpClient(
        (_) => throw http.ClientException('cannot connect to $_key'),
      );
      final error = await _errorOf(
        OwnVoiceService(_home()).transcribe(
          client: client,
          apiKey: _key,
          audio: Uint8List.fromList(_audio),
          fileName: 'recording.wav',
        ),
      );
      expect(error.kind, VoiceCallErrorKind.offline);
      expect(error.toString(), isNot(contains(_key)));
    });

    test('a redirect is not followed', () async {
      final client = FakeHttpClient(
        (_) => streamResponse(
          302,
          const [],
          headers: {'location': 'https://elsewhere.example.net/audio'},
        ),
      );
      final error = await _errorOf(
        OwnVoiceService(_home()).speak(client: client, apiKey: _key, text: 'x'),
      );
      expect(error.kind, VoiceCallErrorKind.failed);
      expect(client.requests, hasLength(1));
      expect(client.requests.single.followRedirects, isFalse);
    });
  });

  group('voiceRequest destinations', () {
    test('the built-in services stay https only', () async {
      final client = FakeHttpClient((_) => streamResponse(200, const [1]));
      final error = await _errorOf(
        voiceRequest(
          client,
          http.Request('GET', Uri.parse('http://api.openai.com/v1/x')),
          allowHost: (_) => true,
        ),
      );
      expect(error.kind, VoiceCallErrorKind.failed);
      expect(client.requests, isEmpty);
    });

    test('a pinned origin must match scheme, host and port exactly', () async {
      final client = FakeHttpClient((_) => streamResponse(200, const [1]));
      final pinned = Uri.parse('http://192.168.1.20:8080');
      Future<void> send(String url) => voiceRequest(
        client,
        http.Request('GET', Uri.parse(url)),
        allowHost: (h) => h == '192.168.1.20',
        pinnedOrigin: pinned,
      );

      for (final String wrong in <String>[
        'http://192.168.1.20:9090/x',
        'https://192.168.1.20:8080/x',
        'http://192.168.1.21:8080/x',
      ]) {
        expect(
          (await _errorOf(send(wrong))).kind,
          VoiceCallErrorKind.failed,
          reason: wrong,
        );
      }
      expect(client.requests, isEmpty);

      await send('http://192.168.1.20:8080/x');
      expect(
        client.requests.single.url.toString(),
        'http://192.168.1.20:8080/x',
      );
    });

    test('plain http to a public pinned host is refused', () {
      expect(
        destinationAllowed(
          Uri.parse('http://example.com/v1/audio/speech'),
          allowHost: (_) => true,
          pinnedOrigin: Uri.parse('http://example.com/v1'),
        ),
        isFalse,
      );
      expect(
        destinationAllowed(
          Uri.parse('http://10.0.0.5/v1/audio/speech'),
          allowHost: (_) => true,
          pinnedOrigin: Uri.parse('http://10.0.0.5'),
        ),
        isTrue,
      );
    });
  });

  group('own voice settings', () {
    test('an own_ id is an own setting; other values are not', () {
      expect(isOwnVoiceSetting('own_abc123'), isTrue);
      expect(isOwnVoiceSetting('own_'), isFalse);
      expect(isOwnVoiceSetting('openai'), isFalse);
      expect(isOwnVoiceSetting(null), isFalse);
      expect(voiceServiceFromSetting('own_abc123'), VoiceService.phone);
    });
  });
}
