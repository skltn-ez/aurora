import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/keyed_voice.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

const _wavBytes = <int>[82, 73, 70, 70, 1, 2, 3];

class _Rig {
  _Rig({
    this.choice = VoiceService.openai,
    Map<VoiceService, String?>? keys,
    this.service,
    FakeHttpClient? http,
    Duration requestTimeout = const Duration(seconds: 45),
    Duration silence = const Duration(milliseconds: 80),
    Duration maxRecord = const Duration(seconds: 30),
  }) : keys = keys ?? {VoiceService.openai: kTestKey},
       http = http ?? FakeHttpClient((_) => streamResponse(500, const [])),
       requestTimeout = requestTimeout,
       silence = silence,
       maxRecord = maxRecord {
    permissions = FakePermissions();
    recorder = FakeRecorder();
    streamRecorder = FakeStreamRecorder();
    player = FakeClipPlayer();
    files = FakeVoiceFiles();
    phoneRecognizer = FakeRecognizer();
    phoneSpeaker = FakeSpeaker();
    phone = buildPhone(
      permissions: permissions,
      recognizer: phoneRecognizer,
      speaker: phoneSpeaker,
      silence: const Duration(milliseconds: 80),
      max: const Duration(seconds: 30),
    );
    ports = buildPorts(
      permissions: permissions,
      recorder: recorder,
      streamRecorder: streamRecorder,
      liveSocket: () {
        final FakeLiveSocket socket = FakeLiveSocket();
        liveSockets.add(socket);
        return socket;
      },
      player: player,
      files: files,
    );
    voice = KeyedVoice(
      readKey: (service) async => this.keys[service],
      choice: choice,
      transport: this.http,
      phone: phone,
      onFallbackNotice: notices.add,
      native: ports,
      service: service,
      requestTimeout: requestTimeout,
      silenceDuration: silence,
      maxRecordDuration: maxRecord,
    );
  }

  final VoiceService choice;
  final Map<VoiceService, String?> keys;
  final FakeKeyedService? service;
  final FakeHttpClient http;
  final Duration requestTimeout;
  final Duration silence;
  final Duration maxRecord;
  final List<String> notices = <String>[];

  late final FakePermissions permissions;
  late final FakeRecorder recorder;
  late final FakeStreamRecorder streamRecorder;
  final List<FakeLiveSocket> liveSockets = <FakeLiveSocket>[];
  late final FakeClipPlayer player;
  late final FakeVoiceFiles files;
  late final FakeRecognizer phoneRecognizer;
  late final FakeSpeaker phoneSpeaker;
  late final PhoneVoice phone;
  late final NativeVoicePorts ports;
  late final KeyedVoice voice;

  /// Starts a listen, waits until the recorder has run [call] times, then
  /// plants fake audio bytes where the recorder "wrote" them.
  Future<
    ({
      List<VoiceEvent> events,
      Completer<void> done,
      StreamSubscription<VoiceEvent> sub,
    })
  >
  startListen({int call = 1}) async {
    final events = <VoiceEvent>[];
    final done = Completer<void>();
    final sub = voice.listen().listen(events.add, onDone: done.complete);
    await until(() => recorder.startCalls == call);
    files.files[recorder.startedPath!] = Uint8List.fromList(_wavBytes);
    return (events: events, done: done, sub: sub);
  }
}

void main() {
  group('KeyedVoice.listen', () {
    test('openai: records, sends and ends with Heard', () async {
      final rig = _Rig(
        http: FakeHttpClient((_) => jsonResponse(const {'text': 'buy milk'})),
      );
      final run = await rig.startListen();

      rig.recorder.emitLevel(0.5);
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.last, isA<Heard>());
      expect((run.events.last as Heard).text, 'buy milk');

      final request = rig.http.requests.single;
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://api.openai.com/v1/audio/transcriptions',
      );
      expect(request.url.toString(), isNot(contains(kTestKey)));
      expect(request.headers['Authorization'], 'Bearer $kTestKey');

      // The recording temp file is gone.
      expect(rig.files.files, isEmpty);
      expect(rig.files.deleted, isNotEmpty);
      expect(rig.notices, isEmpty);
      // Other services keep the file recorder and never open a live socket.
      expect(rig.streamRecorder.startCalls, 0);
      expect(rig.liveSockets, isEmpty);
    });

    test('reads the key only when a keyed listen runs', () async {
      var reads = 0;
      final rig = _Rig();
      final voice = KeyedVoice(
        readKey: (s) async {
          reads++;
          return kTestKey;
        },
        choice: VoiceService.openai,
        transport: rig.http,
        phone: rig.phone,
        native: rig.ports,
        service: FakeKeyedService(VoiceService.openai),
      );
      expect(reads, 0);
      final events = <VoiceEvent>[];
      final done = Completer<void>();
      final sub = voice.listen().listen(events.add, onDone: done.complete);
      await until(() => rig.recorder.startCalls == 1);
      await voice.finish();
      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();
      expect(reads, 1);
    });

    test('401 falls back to the phone voice once and notices', () async {
      final rig = _Rig(
        http: FakeHttpClient((_) => streamResponse(401, const [123])),
      );
      final run = await rig.startListen();

      unawaited(rig.voice.finish());
      // Wait for the fallback to start the phone listener.
      await until(() => rig.phoneRecognizer.listenCalls == 1);
      rig.phoneRecognizer.say('phone words');
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.last, isA<Heard>());
      expect((run.events.last as Heard).text, 'phone words');
      expect(rig.notices, hasLength(1));
      expect(rig.notices.single, isNot(contains(kTestKey)));
      expect(rig.notices.single, contains('OpenAI'));
      // Only one HTTP attempt: fallback happened once.
      expect(rig.http.requests, hasLength(1));
    });

    test('offline falls back to the phone voice', () async {
      final rig = _Rig(
        http: FakeHttpClient((_) => throw http.ClientException('no route')),
      );
      final run = await rig.startListen();

      unawaited(rig.voice.finish());
      await until(() => rig.phoneRecognizer.listenCalls == 1);
      rig.phoneRecognizer.say('still here');
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect((run.events.last as Heard).text, 'still here');
      expect(rig.notices, hasLength(1));
    });

    test('timeout falls back to the phone voice', () async {
      final rig = _Rig(
        requestTimeout: const Duration(milliseconds: 60),
        http: FakeHttpClient((_) => Completer<http.StreamedResponse>().future),
      );
      final run = await rig.startListen();

      unawaited(rig.voice.finish());
      await until(() => rig.phoneRecognizer.listenCalls == 1);
      rig.phoneRecognizer.say('after timeout');
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect((run.events.last as Heard).text, 'after timeout');
      expect(rig.notices, hasLength(1));
    });

    test('the notice is one-time across requests', () async {
      final rig = _Rig(
        http: FakeHttpClient((_) => streamResponse(500, const [])),
      );
      for (var i = 0; i < 2; i++) {
        final run = await rig.startListen(call: i + 1);
        unawaited(rig.voice.finish());
        await until(() => rig.phoneRecognizer.listenCalls == i + 1);
        rig.phoneRecognizer.say('ok $i');
        await rig.voice.finish();
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();
      }
      expect(rig.notices, hasLength(1));
    });

    test('missing key gives badKey and does not fall back', () async {
      final rig = _Rig(keys: {VoiceService.openai: null});
      final run = await rig.startListen();

      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final problem = run.events.last as VoiceProblem;
      expect(problem.kind, VoiceProblemKind.badKey);
      expect(problem.message, isNot(contains(kTestKey)));
      expect(rig.phoneRecognizer.listenCalls, 0);
      expect(rig.notices, isEmpty);
      // Recording file still deleted.
      expect(rig.files.files, isEmpty);
    });

    test('cancel while recording drops everything', () async {
      final rig = _Rig();
      final events = <VoiceEvent>[];
      final done = Completer<void>();
      final sub = rig.voice.listen().listen(events.add, onDone: done.complete);
      await until(() => rig.recorder.startCalls == 1);
      final path = rig.recorder.startedPath!;

      await sub.cancel();
      // A cancelled subscription never gets onDone, so wait for the effect.
      await until(() => rig.files.deleted.contains(path));

      expect(done.isCompleted, isFalse);
      expect(rig.recorder.cancelCalls, 1);
      expect(rig.recorder.stopCalls, 0);
      expect(rig.files.files, isEmpty);
      expect(events.whereType<Heard>(), isEmpty);
      expect(events.whereType<VoiceProblem>(), isEmpty);
    });

    test('cancel during the service call deletes the file', () async {
      final rig = _Rig(
        requestTimeout: const Duration(seconds: 30),
        http: FakeHttpClient((_) => Completer<http.StreamedResponse>().future),
      );
      final events = <VoiceEvent>[];
      final done = Completer<void>();
      final sub = rig.voice.listen().listen(events.add, onDone: done.complete);
      await until(() => rig.recorder.startCalls == 1);
      final path = rig.recorder.startedPath!;
      rig.files.files[path] = Uint8List.fromList(_wavBytes);

      final finishing = rig.voice.finish();
      await until(() => rig.http.requests.isNotEmpty);
      await sub.cancel();
      await finishing.timeout(const Duration(seconds: 2));
      // A cancelled subscription never gets onDone, so wait for the effect.
      await until(() => rig.files.deleted.contains(path));

      expect(done.isCompleted, isFalse);
      expect(rig.files.files, isEmpty);
      expect(events.whereType<Heard>(), isEmpty);
      expect(rig.phoneRecognizer.listenCalls, 0);
    });

    test('a second listen ends the first', () async {
      final rig = _Rig(service: FakeKeyedService(VoiceService.openai));
      final firstEvents = <VoiceEvent>[];
      final firstDone = Completer<void>();
      final firstSub = rig.voice.listen().listen(
        firstEvents.add,
        onDone: firstDone.complete,
      );
      await until(() => rig.recorder.startCalls == 1);

      final secondEvents = <VoiceEvent>[];
      final secondDone = Completer<void>();
      final secondSub = rig.voice.listen().listen(
        secondEvents.add,
        onDone: secondDone.complete,
      );
      await until(() => rig.recorder.startCalls == 2);

      await firstDone.future.timeout(const Duration(seconds: 2));
      await firstSub.cancel();
      await secondSub.cancel();

      expect(firstEvents.last, isA<Heard>());
      expect(rig.recorder.cancelCalls, greaterThanOrEqualTo(1));
      expect(rig.files.files, isEmpty);
    });

    test('silence ends a keyed listen', () async {
      final rig = _Rig(
        service: FakeKeyedService(VoiceService.openai),
        silence: const Duration(milliseconds: 50),
        maxRecord: const Duration(seconds: 30),
      );
      final run = await rig.startListen();
      rig.recorder.emitLevel(0.0);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(rig.recorder.stopCalls, 1);
      expect(run.events.last, isA<Heard>());
    });

    test('max recording length ends a keyed listen', () async {
      final rig = _Rig(
        service: FakeKeyedService(VoiceService.openai),
        silence: const Duration(seconds: 30),
        maxRecord: const Duration(milliseconds: 80),
      );
      final run = await rig.startListen();

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(rig.recorder.stopCalls, 1);
      expect(run.events.last, isA<Heard>());
    });

    test('sweep removes leftovers from a crash', () async {
      final rig = _Rig(service: FakeKeyedService(VoiceService.openai));
      rig.files.files['/tmp/aurora_test/aurora_voice_old.wav'] =
          Uint8List.fromList(const [0]);
      final run = await rig.startListen();
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(rig.files.sweepCalls, greaterThanOrEqualTo(1));
      expect(rig.files.files.keys.where((k) => k.contains('old')), isEmpty);
    });

    test('levels flow while recording', () async {
      final rig = _Rig(service: FakeKeyedService(VoiceService.openai));
      final run = await rig.startListen();
      // One sample per round, until two have arrived. The level stream keeps
      // no buffer, so a sample sent before the listener attaches is lost;
      // checking after each round keeps the count exact.
      for (
        var i = 0;
        run.events.whereType<VoiceLevel>().length < 2 && i < 200;
        i++
      ) {
        rig.recorder.emitLevel(0.4 + i * 0.001);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await rig.voice.finish();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      expect(run.events.whereType<VoiceLevel>(), hasLength(2));
    });
  });

  group('KeyedVoice with choice phone', () {
    test('delegates listen to the phone voice', () async {
      final rig = _Rig(choice: VoiceService.phone);
      final events = <VoiceEvent>[];
      final done = Completer<void>();
      final sub = rig.voice.listen().listen(events.add, onDone: done.complete);
      await until(() => rig.phoneRecognizer.listenCalls == 1);
      rig.phoneRecognizer.say('hi');
      await rig.voice.finish();
      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();
      expect((events.last as Heard).text, 'hi');
      expect(rig.recorder.startCalls, 0);
      expect(rig.http.requests, isEmpty);
    });
  });

  group('KeyedVoice.speak', () {
    test('fetches audio, plays it and deletes the file', () async {
      final rig = _Rig(service: FakeKeyedService(VoiceService.openai));
      rig.player.gate = Completer<void>();

      final speaking = rig.voice.speak('read this aloud');
      await until(() => rig.player.playCalls == 1);
      final played = rig.player.playedPath!;
      expect(rig.files.files[played], isNotNull);
      expect(rig.files.files[played]!.length, 3);

      rig.player.gate!.complete();
      await speaking.timeout(const Duration(seconds: 2));
      expect(rig.files.files, isEmpty);
      expect(rig.files.deleted, contains(played));
    });

    test('caps text at 1000 characters', () async {
      final service = FakeKeyedService(VoiceService.openai);
      final rig = _Rig(service: service);
      await rig.voice.speak('x' * 1200);
      expect(service.lastText!.length, 1000);
    });

    test('service failure falls back to phone speak with one notice', () async {
      final service = FakeKeyedService(VoiceService.openai)
        ..error = const VoiceCallError(VoiceCallErrorKind.offline);
      final rig = _Rig(service: service);

      await rig.voice.speak('one');
      await rig.voice.speak('two');

      expect(rig.phoneSpeaker.spoken, ['one', 'two']);
      expect(rig.notices, hasLength(1));
      expect(rig.notices.single, isNot(contains(kTestKey)));
    });

    test('missing key falls back to phone speak', () async {
      final rig = _Rig(
        keys: {VoiceService.openai: null},
        service: FakeKeyedService(VoiceService.openai),
      );
      await rig.voice.speak('hello');
      expect(rig.phoneSpeaker.spoken, ['hello']);
      expect(rig.notices.single, contains('OpenAI'));
    });

    test('stopSpeaking releases playback and deletes the file', () async {
      final rig = _Rig(service: FakeKeyedService(VoiceService.openai));
      rig.player.gate = Completer<void>();

      final speaking = rig.voice.speak('long answer');
      await until(() => rig.player.playCalls == 1);
      final played = rig.player.playedPath!;
      await rig.voice.stopSpeaking();
      await speaking.timeout(const Duration(seconds: 2));
      expect(rig.player.stopCalls, greaterThanOrEqualTo(1));
      expect(rig.files.files, isEmpty);
      expect(rig.files.deleted, contains(played));
    });
  });
}
