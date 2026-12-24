import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/shell/ports/voice_switch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../agent/remote/support.dart';
import '../platform/voice/helpers.dart';

const String _key = 'own-key-0123456789abcdef';

/// A phone voice that records what it was asked to do.
final class _FakePhone implements Voice {
  final List<String> spoken = <String>[];
  int listenCalls = 0;
  int finishCalls = 0;
  int stopCalls = 0;

  @override
  Stream<VoiceEvent> listen() {
    listenCalls++;
    return Stream<VoiceEvent>.value(const Heard('phone words'));
  }

  @override
  Future<void> finish() async => finishCalls++;

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stopSpeaking() async => stopCalls++;
}

final class _Rig {
  _Rig({this.setting, this.ownVoice = false}) {
    store = OwnServiceStore(secrets);
    vault = KeyVault(
      store: secrets,
      transport: AiTransport(client: http_),
      ownServices: store,
    );
    voice = SwitchingVoice(
      setting: () async => setting,
      ownVoiceSetting: () async => ownVoice,
      vault: vault,
      ownServices: store,
      phone: phone,
      client: http_,
      native: NativeVoicePorts(
        permissions: permissions,
        recorder: recorder,
        clipPlayer: player,
        files: files,
        recognizer: FakeRecognizer(),
        speaker: FakeSpeaker(),
      ),
    );
  }

  /// The setting as Settings holds it now: a built-in name or an own id.
  String? setting;
  bool ownVoice;
  final MemorySecretStore secrets = MemorySecretStore();
  final FakeHttpClient http_ = FakeHttpClient(_answer);
  final _FakePhone phone = _FakePhone();
  final FakePermissions permissions = FakePermissions();
  final FakeRecorder recorder = FakeRecorder();
  final FakeClipPlayer player = FakeClipPlayer();
  final FakeVoiceFiles files = FakeVoiceFiles();
  late final OwnServiceStore store;
  late final KeyVault vault;
  late final SwitchingVoice voice;

  /// Answers transcription with words and speech with three bytes.
  static http.StreamedResponse _answer(http.BaseRequest request) {
    if (request.url.path.endsWith('/audio/transcriptions')) {
      return jsonResponse(const {'text': 'add milk'});
    }
    return streamResponse(200, const [7, 7, 7]);
  }

  /// Saves a home own service and returns its id.
  Future<String> saveOwn({
    String url = 'https://192.168.1.20:8080/v1',
    String? key = _key,
    String? hear = 'whisper-1',
    String? say = 'tts-1',
    String? sound = 'nova',
  }) async {
    final OwnSaveResult result = await store.save(
      url: url,
      key: key,
      name: 'Kitchen',
      updateVoice: true,
      hear: hear,
      say: say,
      sound: sound,
    );
    return (result as OwnSaveSuccess).service.id;
  }

  /// Listens once through the keyed recorder and ends with [finish].
  Future<List<VoiceEvent>> listenAndFinish() async {
    final List<VoiceEvent> events = <VoiceEvent>[];
    final Completer<void> done = Completer<void>();
    final StreamSubscription<VoiceEvent> sub = voice.listen().listen(
      events.add,
      onDone: done.complete,
    );
    await until(() => recorder.startCalls == 1);
    files.files[recorder.startedPath!] = Uint8List.fromList(const [1, 2, 3]);
    await voice.finish();
    await done.future.timeout(const Duration(seconds: 2));
    await sub.cancel();
    return events;
  }

  List<http.BaseRequest> get sent => http_.requests;
}

void main() {
  test('hearing and speaking go to the saved own service', () async {
    final rig = _Rig(ownVoice: true);
    final String id = await rig.saveOwn();
    rig.setting = id;

    final events = await rig.listenAndFinish();
    expect((events.last as Heard).text, 'add milk');
    final heard = rig.sent.single as http.MultipartRequest;
    expect(
      heard.url.toString(),
      'https://192.168.1.20:8080/v1/audio/transcriptions',
    );
    expect(heard.fields['model'], 'whisper-1');
    expect(heard.headers['Authorization'], 'Bearer $_key');

    await rig.voice.speak('Milk added.');
    final spoken = rig.sent.last as http.Request;
    expect(spoken.url.toString(), 'https://192.168.1.20:8080/v1/audio/speech');
    expect((jsonDecode(spoken.body) as Map<String, Object?>)['voice'], 'nova');
    expect(rig.player.playCalls, 1);
    expect(rig.phone.spoken, isEmpty);
    expect(rig.phone.listenCalls, 0);

    // The key never reaches an address.
    for (final request in rig.sent) {
      expect(request.url.toString(), isNot(contains(_key)));
    }
  });

  test('a keyless home server is called with no Authorization', () async {
    final rig = _Rig();
    rig.setting = await rig.saveOwn(key: null);

    await rig.listenAndFinish();

    expect(rig.sent.single.headers.containsKey('Authorization'), isFalse);
  });

  test('without a hear model listening uses the phone', () async {
    final rig = _Rig(ownVoice: true);
    rig.setting = await rig.saveOwn(hear: null);

    final events = await collect(rig.voice.listen());

    expect((events.single as Heard).text, 'phone words');
    expect(rig.phone.listenCalls, 1);
    expect(rig.recorder.startCalls, 0);
    expect(rig.sent, isEmpty);

    await rig.voice.speak('Still the server.');
    expect(rig.sent.single.url.path, endsWith('/audio/speech'));
  });

  test('without a say model speaking uses the phone', () async {
    final rig = _Rig();
    rig.setting = await rig.saveOwn(say: null);

    await rig.voice.speak('Read this.');
    expect(rig.phone.spoken, ['Read this.']);
    expect(rig.sent, isEmpty);
    expect(rig.player.playCalls, 0);

    await rig.listenAndFinish();
    expect(rig.sent.single.url.path, endsWith('/audio/transcriptions'));
  });

  test('a changed address applies at the next call', () async {
    final rig = _Rig(ownVoice: true);
    final String id = await rig.saveOwn();
    rig.setting = id;
    await rig.voice.speak('first');

    await rig.store.save(
      id: id,
      url: 'https://192.168.1.30:9000/v1',
      key: 'new-key-0123456789abcdef',
      name: 'Kitchen',
    );
    await rig.voice.speak('second');

    expect(
      rig.sent.last.url.toString(),
      'https://192.168.1.30:9000/v1/audio/speech',
    );
    expect(
      rig.sent.last.headers['Authorization'],
      'Bearer new-key-0123456789abcdef',
    );
  });

  test('a removed service means the phone voice', () async {
    final rig = _Rig();
    final String id = await rig.saveOwn();
    rig.setting = id;
    await rig.store.remove(id);

    await rig.voice.speak('Phone now.');
    final events = await collect(rig.voice.listen());

    expect(rig.phone.spoken, ['Phone now.']);
    expect((events.single as Heard).text, 'phone words');
    expect(rig.sent, isEmpty);
  });

  test('an unknown own id means the phone voice', () async {
    final rig = _Rig(setting: 'own_missing1');

    await rig.voice.speak('Hello.');

    expect(rig.phone.spoken, ['Hello.']);
    expect(rig.sent, isEmpty);
  });

  test(
    'the setting is read fresh: switching back to the phone works',
    () async {
      final rig = _Rig(ownVoice: true);
      rig.setting = await rig.saveOwn();
      await rig.voice.speak('to the server');
      expect(rig.sent, hasLength(1));

      rig.setting = 'phone';
      await rig.voice.speak('to the phone');

      expect(rig.phone.spoken, ['to the phone']);
      expect(rig.sent, hasLength(1));
    },
  );

  test('a failing server speaks through the phone instead', () async {
    final rig = _Rig(ownVoice: true);
    rig.setting = await rig.saveOwn();
    rig.http_.handler = (_) => streamResponse(500, const []);

    await rig.voice.speak('Still spoken.');

    expect(rig.phone.spoken, ['Still spoken.']);
    expect(rig.player.playCalls, 0);
  });

  test('with the own voice switch off the phone reads aloud', () async {
    final rig = _Rig();
    rig.setting = await rig.saveOwn();

    await rig.voice.speak('Read this on the phone.');

    expect(rig.phone.spoken, ['Read this on the phone.']);
    expect(rig.sent, isEmpty);
    expect(rig.player.playCalls, 0);
  });

  test(
    'with the switch off a keyed service is never called to speak',
    () async {
      final rig = _Rig(setting: 'openai');

      await rig.voice.speak('OpenAI is off.');
      await rig.voice.stopSpeaking();

      expect(rig.phone.spoken, ['OpenAI is off.']);
      expect(rig.sent, isEmpty);
      expect(rig.player.playCalls, 0);
    },
  );

  test(
    'listening still follows the keyed service when own voice is off',
    () async {
      final rig = _Rig();
      rig.setting = await rig.saveOwn();

      await rig.listenAndFinish();

      expect(rig.sent.single.url.path, endsWith('/audio/transcriptions'));
      expect(rig.phone.listenCalls, 0);
    },
  );

  test('with the switch on a keyed service speaks', () async {
    final rig = _Rig(ownVoice: true, setting: 'openai');
    rig.secrets.data['aurora.ai.key.openai'] = _key;

    await rig.voice.speak('Read this on the server.');

    expect(rig.sent, hasLength(1));
    expect(rig.sent.single.url.path, endsWith('/audio/speech'));
    expect(rig.phone.spoken, isEmpty);
  });
}
