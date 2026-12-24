import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/deepgram_live.dart';
import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/keyed_voice.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

String _result(String transcript, {bool isFinal = false}) => jsonEncode({
  'type': 'Results',
  'is_final': isFinal,
  'speech_final': false,
  'from_finalize': false,
  'channel': {
    'alternatives': [
      {'transcript': transcript},
    ],
  },
});

const String _metadata = '{"type":"Metadata"}';

http.StreamedResponse _deepgramResponse(String transcript) => jsonResponse({
  'results': {
    'channels': [
      {
        'alternatives': [
          {'transcript': transcript},
        ],
      },
    ],
  },
});

List<int> _samples(int length, int seed) =>
    List<int>.generate(length, (int i) => (i * 7 + seed) % 251);

/// 16 bit little endian samples at about 0.5 of full scale.
List<int> _loudSamples(int length) {
  final ByteData data = ByteData(length);
  for (var i = 0; i + 1 < length; i += 2) {
    data.setInt16(i, (i ~/ 2).isEven ? 16384 : -16384, Endian.little);
  }
  return data.buffer.asUint8List();
}

class _LiveRig {
  _LiveRig({
    Map<VoiceService, String?>? keys,
    this.service,
    FakeHttpClient? http,
    this.connectGate,
    this.connectError,
    Duration silence = const Duration(seconds: 30),
    Duration maxRecord = const Duration(seconds: 30),
    this.finishWait = const Duration(milliseconds: 120),
    Duration keepAlive = const Duration(seconds: 4),
  }) : keys = keys ?? {VoiceService.deepgram: kTestKey},
       http =
           http ?? FakeHttpClient((_) => _deepgramResponse('recorded words')) {
    permissions = FakePermissions();
    streamRecorder = FakeStreamRecorder();
    recorder = FakeRecorder();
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
        final FakeLiveSocket socket = FakeLiveSocket()
          ..connectGate = connectGate
          ..connectError = connectError;
        sockets.add(socket);
        return socket;
      },
      player: player,
      files: files,
    );
    voice = KeyedVoice(
      readKey: (VoiceService s) async => this.keys[s],
      choice: VoiceService.deepgram,
      transport: this.http,
      phone: phone,
      onFallbackNotice: notices.add,
      native: ports,
      service: service,
      silenceDuration: silence,
      maxRecordDuration: maxRecord,
      deepgramFinishWait: finishWait,
      deepgramKeepAlive: keepAlive,
    );
  }

  final Map<VoiceService, String?> keys;
  final FakeKeyedService? service;
  final FakeHttpClient http;
  final Completer<void>? connectGate;
  final Object? connectError;
  final Duration finishWait;
  final List<String> notices = <String>[];
  final List<FakeLiveSocket> sockets = <FakeLiveSocket>[];

  late final FakePermissions permissions;
  late final FakeStreamRecorder streamRecorder;
  late final FakeRecorder recorder;
  late final FakeClipPlayer player;
  late final FakeVoiceFiles files;
  late final FakeRecognizer phoneRecognizer;
  late final FakeSpeaker phoneSpeaker;
  late final PhoneVoice phone;
  late final NativeVoicePorts ports;
  late final KeyedVoice voice;

  Future<
    ({
      List<VoiceEvent> events,
      Completer<void> done,
      StreamSubscription<VoiceEvent> sub,
    })
  >
  startListen({int call = 1}) async {
    final List<VoiceEvent> events = <VoiceEvent>[];
    final Completer<void> done = Completer<void>();
    final StreamSubscription<VoiceEvent> sub = voice.listen().listen(
      events.add,
      onDone: done.complete,
    );
    await until(() => streamRecorder.startCalls == call);
    await until(() => sockets.length >= call);
    return (events: events, done: done, sub: sub);
  }
}

void _expectWav(Uint8List wav, List<int> samples) {
  expect(wav.length, 44 + samples.length);
  expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
  expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
  expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
  final ByteData view = ByteData.sublistView(wav);
  expect(view.getUint32(4, Endian.little), 36 + samples.length);
  expect(view.getUint16(20, Endian.little), 1);
  expect(view.getUint16(22, Endian.little), 1);
  expect(view.getUint32(24, Endian.little), 16000);
  expect(view.getUint32(28, Endian.little), 32000);
  expect(view.getUint16(32, Endian.little), 2);
  expect(view.getUint16(34, Endian.little), 16);
  expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
  expect(view.getUint32(40, Endian.little), samples.length);
  expect(wav.sublist(44), samples);
}

void main() {
  group('Deepgram live listen', () {
    test('interim then final joined into whole words', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      socket.emitText(_result('hello'));
      await until(() => run.events.whereType<PartialWords>().isNotEmpty);
      socket.emitText(_result('hello world'));
      socket.emitText(_result('hello world', isFinal: true));
      socket.emitText(_result('again'));
      socket.emitText(_result('again', isFinal: true));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<PartialWords>().map((p) => p.text).toList(), [
        'hello',
        'hello world',
        'hello world again',
      ]);
      expect(run.events.whereType<Heard>().single.text, 'hello world again');
      expect(run.events.whereType<Heard>(), hasLength(1));
      expect(rig.service, isNull);
      expect(rig.http.requests, isEmpty);
      expect(rig.notices, isEmpty);
    });

    test('several finals join with one space', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      socket.emitText(_result('one', isFinal: true));
      socket.emitText(_result('two', isFinal: true));
      socket.emitText(_result('three', isFinal: true));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'one two three');
    });

    test('unicode words join the same way', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      socket.emitText(_result('こんにちは', isFinal: true));
      socket.emitText(_result('café'));
      socket.emitText(_result('café', isFinal: true));
      socket.emitText(_result('世界', isFinal: true));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'こんにちは café 世界');
    });

    test(
      'samples recorded before the socket opens go first and in order',
      () async {
        final Completer<void> gate = Completer<void>();
        final _LiveRig rig = _LiveRig(connectGate: gate);
        final List<int> before = _samples(3200, 3);
        final List<int> after = _samples(1800, 9);

        final events = <VoiceEvent>[];
        final done = Completer<void>();
        final sub = rig.voice.listen().listen(
          events.add,
          onDone: done.complete,
        );
        await until(() => rig.streamRecorder.startCalls == 1);
        await until(() => rig.sockets.isNotEmpty);
        final socket = rig.sockets.single;
        await until(() => socket.connectCalls == 1);

        rig.streamRecorder.emitSamples(before);
        rig.streamRecorder.emitSamples(after);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(socket.binary, isEmpty);

        gate.complete();
        await until(() => socket.connected && socket.binary.isNotEmpty);
        expect(socket.binary.first, before);

        unawaited(rig.voice.finish());
        await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
        socket.emitText(_metadata);
        await done.future.timeout(const Duration(seconds: 2));
        await sub.cancel();

        expect(socket.binary.expand((Uint8List b) => b).toList(), <int>[
          ...before,
          ...after,
        ]);
        expect(socket.binary.every((b) => b.isNotEmpty), isTrue);
      },
    );

    test(
      'a refused key falls back to the recorded way and then the phone',
      () async {
        final _LiveRig rig = _LiveRig(
          connectError: const VoiceCallError(VoiceCallErrorKind.badKey),
          http: FakeHttpClient((_) => streamResponse(401, const [1])),
        );
        final run = await rig.startListen();
        final socket = rig.sockets.single;
        rig.streamRecorder.emitSamples(_samples(640, 1));
        await until(() => socket.connectCalls == 1);

        unawaited(rig.voice.finish());
        await until(() => rig.phoneRecognizer.listenCalls == 1);
        rig.phoneRecognizer.say('phone words');
        await rig.voice.finish();
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();

        expect(run.events.whereType<Heard>().single.text, 'phone words');
        expect(rig.notices, hasLength(1));
        expect(rig.notices.single, isNot(contains(kTestKey)));
        expect(rig.http.requests, hasLength(1));
        expect(
          rig.http.requests.single.url.toString(),
          isNot(contains(kTestKey)),
        );
        expect(socket.uri.toString(), isNot(contains(kTestKey)));
      },
    );

    test('a connection that opens after the end is closed', () async {
      final gate = Completer<void>();
      final rig = _LiveRig(connectGate: gate);
      final done = rig.voice.listen().toList();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await rig.voice.finish();
      await done;
      final int before = rig.sockets.single.closeCalls;
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(rig.sockets.single.connected, isTrue);
      expect(rig.sockets.single.closeCalls, greaterThan(before));
    });

    test('a connection that never opens still sends the recording', () async {
      final Completer<void> gate = Completer<void>();
      final _LiveRig rig = _LiveRig(connectGate: gate);
      final List<int> pcm = _samples(640, 5);
      final List<Uint8List> bodies = <Uint8List>[];
      rig.http.handler = (http.BaseRequest request) {
        bodies.add((request as http.Request).bodyBytes);
        return _deepgramResponse('from file');
      };
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connectCalls == 1);
      rig.streamRecorder.emitSamples(pcm);

      unawaited(rig.voice.finish());
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      gate.complete();

      expect(run.events.whereType<Heard>().single.text, 'from file');
      expect(bodies, hasLength(1));
      _expectWav(bodies.single, pcm);
      final request = rig.http.requests.single as http.Request;
      expect(request.headers['Authorization'], 'Token $kTestKey');
      expect(request.url.toString(), isNot(contains(kTestKey)));
    });

    test('a drop half way keeps every sample for the recorded way', () async {
      final _LiveRig rig = _LiveRig();
      final List<int> first = _samples(3200, 2);
      final List<int> second = _samples(1600, 8);
      final List<Uint8List> bodies = <Uint8List>[];
      rig.http.handler = (http.BaseRequest request) {
        bodies.add((request as http.Request).bodyBytes);
        return _deepgramResponse('everything');
      };
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      rig.streamRecorder.emitSamples(first);
      socket.emitText(_result('half'));
      await until(
        () => run.events.whereType<PartialWords>().any((p) => p.text == 'half'),
      );
      await socket.drop();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      rig.streamRecorder.emitSamples(second);

      unawaited(rig.voice.finish());
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'everything');
      expect(bodies, hasLength(1));
      _expectWav(bodies.single, <int>[...first, ...second]);
    });

    test('late results after CloseStream are kept', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      socket.emitText(_result('start', isFinal: true));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_result('late words', isFinal: true));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'start late words');
      expect(rig.http.requests, isEmpty);
    });

    test('a timeout after CloseStream uses the recorded way', () async {
      final service = FakeKeyedService(VoiceService.deepgram)
        ..transcript = 'recorded words';
      final _LiveRig rig = _LiveRig(
        service: service,
        finishWait: const Duration(milliseconds: 60),
      );
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      rig.streamRecorder.emitSamples(_samples(640, 4));
      socket.emitText(_result('cut off'));

      unawaited(rig.voice.finish());
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'recorded words');
      expect(service.transcribeCalls, 1);
      expect(rig.phoneRecognizer.listenCalls, 0);
    });

    test(
      'if the recorded way fails after a timeout, live words stay',
      () async {
        final service = FakeKeyedService(VoiceService.deepgram)
          ..error = const VoiceCallError(VoiceCallErrorKind.offline);
        final _LiveRig rig = _LiveRig(
          service: service,
          finishWait: const Duration(milliseconds: 60),
        );
        final run = await rig.startListen();
        final socket = rig.sockets.single;
        await until(() => socket.connected);
        rig.streamRecorder.emitSamples(_samples(640, 4));
        socket.emitText(_result('keep these', isFinal: true));

        unawaited(rig.voice.finish());
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();

        expect(run.events.whereType<Heard>().single.text, 'keep these');
        expect(service.transcribeCalls, 1);
        expect(rig.phoneRecognizer.listenCalls, 0);
        expect(rig.notices, isEmpty);
      },
    );

    test('odd and broken messages do not crash anything', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      socket.emitText('not json');
      socket.emitText('[1,2,3]');
      socket.emitText('{"type":"UtteranceEnd"}');
      socket.emitText('{"type":"SpeechStarted"}');
      socket.emitText('{"type":"Results"}');
      socket.emitText(
        '{"type":"Results","is_final":true,"channel":{"alternatives":[]}}',
      );
      socket.emitText(
        '{"type":"Results","channel":{"alternatives":[{"transcript":42}]}}',
      );
      socket.emitBytes(<int>[1, 2, 3]);
      socket.emitText(_result('fine'));

      await until(
        () => run.events.whereType<PartialWords>().any((p) => p.text == 'fine'),
      );
      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'fine');
    });

    test(
      'an Error message falls back to the recording without a message',
      () async {
        final _LiveRig rig = _LiveRig();
        final List<int> pcm = _samples(640, 6);
        final List<Uint8List> bodies = <Uint8List>[];
        rig.http.handler = (http.BaseRequest request) {
          bodies.add((request as http.Request).bodyBytes);
          return _deepgramResponse('from file');
        };
        final run = await rig.startListen();
        final socket = rig.sockets.single;
        await until(() => socket.connected);
        rig.streamRecorder.emitSamples(pcm);
        socket.emitText(_result('before error'));

        socket.emitText('{"type":"Error"}');
        unawaited(rig.voice.finish());
        await run.done.future.timeout(const Duration(seconds: 2));
        await run.sub.cancel();

        expect(run.events.whereType<Heard>().single.text, 'from file');
        expect(run.events.whereType<VoiceProblem>(), isEmpty);
        _expectWav(bodies.single, pcm);
      },
    );

    test('silence ends listening', () async {
      final _LiveRig rig = _LiveRig(silence: const Duration(milliseconds: 60));
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(rig.streamRecorder.stopCalls, 1);
      expect(run.events.whereType<Heard>(), hasLength(1));
      expect(run.events.whereType<Heard>().single.text, '');
    });

    test('new words reset the silence timer', () async {
      final _LiveRig rig = _LiveRig(silence: const Duration(milliseconds: 140));
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);

      await Future<void>.delayed(const Duration(milliseconds: 70));
      socket.emitText(_result('still here'));
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(run.done.isCompleted, isFalse);

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      expect(run.events.whereType<Heard>().single.text, 'still here');
    });

    test('the 60 second limit ends listening', () async {
      final _LiveRig rig = _LiveRig(
        silence: const Duration(seconds: 30),
        maxRecord: const Duration(milliseconds: 70),
      );
      final run = await rig.startListen();
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(rig.streamRecorder.stopCalls, 1);
      expect(run.events.whereType<Heard>(), hasLength(1));
    });

    test('loud audio with no live words uses the recorded way once', () async {
      final service = FakeKeyedService(VoiceService.deepgram)
        ..transcript = 'from recording';
      final _LiveRig rig = _LiveRig(service: service);
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      rig.streamRecorder.emitSamples(_loudSamples(640));
      rig.streamRecorder.emitLevel(0.5);

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'from recording');
      expect(service.transcribeCalls, 1);
    });

    test('missing key gives badKey before recording or connecting', () async {
      final _LiveRig rig = _LiveRig(keys: {VoiceService.deepgram: null});
      final List<VoiceEvent> events = <VoiceEvent>[];
      final Completer<void> done = Completer<void>();
      final StreamSubscription<VoiceEvent> sub = rig.voice.listen().listen(
        events.add,
        onDone: done.complete,
      );
      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();

      final VoiceProblem problem = events.whereType<VoiceProblem>().single;
      expect(problem.kind, VoiceProblemKind.badKey);
      expect(problem.message, contains('Deepgram'));
      expect(rig.streamRecorder.startCalls, 0);
      expect(rig.sockets, isEmpty);
    });

    test('KeepAlive is sent on a quiet connection', () async {
      final _LiveRig rig = _LiveRig(
        keepAlive: const Duration(milliseconds: 30),
      );
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      await until(() => socket.text.contains(kDeepgramKeepAliveMessage));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
    });

    test(
      'cancel while connecting stops everything and sends no event',
      () async {
        final Completer<void> gate = Completer<void>();
        final _LiveRig rig = _LiveRig(connectGate: gate);
        final run = await rig.startListen();
        final socket = rig.sockets.single;
        await until(() => socket.connectCalls == 1);

        await run.sub.cancel();
        await until(() => socket.closed && rig.streamRecorder.cancelCalls == 1);
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(run.done.isCompleted, isFalse);
        expect(run.events, isEmpty);
        expect(rig.phoneRecognizer.listenCalls, 0);
      },
    );

    test('cancel while waiting for the final results sends no event', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      socket.emitText(_result('almost'));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      await run.sub.cancel();
      await until(() => socket.closed);

      expect(run.done.isCompleted, isFalse);
      expect(run.events.whereType<Heard>(), isEmpty);
      expect(rig.http.requests, isEmpty);
    });

    test('cancel during the recorded call drops the result', () async {
      final _LiveRig rig = _LiveRig(
        connectError: const VoiceCallError(VoiceCallErrorKind.offline),
        http: FakeHttpClient((_) => Completer<http.StreamedResponse>().future),
      );
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connectCalls == 1);
      rig.streamRecorder.emitSamples(_samples(640, 1));

      unawaited(rig.voice.finish());
      await until(() => rig.http.requests.isNotEmpty);
      await run.sub.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(run.events.whereType<Heard>(), isEmpty);
      expect(rig.phoneRecognizer.listenCalls, 0);
    });

    test('a second listen ends the first with the words so far', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      socket.emitText(_result('hello'));
      await until(
        () =>
            run.events.whereType<PartialWords>().any((p) => p.text == 'hello'),
      );

      final secondRun = await rig.startListen(call: 2);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();
      await secondRun.sub.cancel();

      expect(run.events.whereType<Heard>().single.text, 'hello');
      expect(socket.closed, isTrue);
      expect(rig.streamRecorder.cancelCalls, greaterThanOrEqualTo(1));
    });

    test('the key is only in the Authorization header', () async {
      final _LiveRig rig = _LiveRig();
      final run = await rig.startListen();
      final socket = rig.sockets.single;
      await until(() => socket.connected);
      socket.emitText(_result('hi', isFinal: true));

      unawaited(rig.voice.finish());
      await until(() => socket.text.contains(kDeepgramCloseStreamMessage));
      socket.emitText(_metadata);
      await run.done.future.timeout(const Duration(seconds: 2));
      await run.sub.cancel();

      final Uri uri = socket.uri!;
      expect(socket.headers!['Authorization'], 'Token $kTestKey');
      expect(uri.toString(), isNot(contains(kTestKey)));
      expect(uri.host, 'api.deepgram.com');
      expect(uri.scheme, 'wss');
      expect(uri.queryParameters['model'], 'nova-3');
      expect(uri.queryParameters['language'], 'multi');
      expect(uri.queryParameters['smart_format'], 'true');
      expect(uri.queryParameters['interim_results'], 'true');
      expect(uri.queryParameters['encoding'], 'linear16');
      expect(uri.queryParameters['sample_rate'], '16000');
      expect(uri.queryParameters['channels'], '1');
      expect(uri.queryParameters['endpointing'], '100');
      expect(
        run.events.map((VoiceEvent e) => e.toString()),
        everyElement(isNot(contains(kTestKey))),
      );
    });
  });
}
