import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/keyed_services.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:http/http.dart' as http;

/// A scripted [http.Client]: every request goes to [handler].
class FakeHttpClient extends http.BaseClient {
  FakeHttpClient(this.handler);

  FutureOr<http.StreamedResponse> Function(http.BaseRequest request) handler;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    return handler(request);
  }
}

/// A [http.StreamedResponse] over a single in-memory body.
http.StreamedResponse streamResponse(
  int status,
  List<int> body, {
  Map<String, String>? headers,
}) => http.StreamedResponse(
  Stream.value(body),
  status,
  headers: headers ?? const {},
  contentLength: body.length,
);

http.StreamedResponse jsonResponse(
  Map<String, Object?> body, {
  int status = 200,
}) => streamResponse(
  status,
  utf8.encode(jsonEncode(body)),
  headers: {'content-type': 'application/json'},
);

/// Collects stream events until [done] or a timeout.
Future<List<VoiceEvent>> collect(
  Stream<VoiceEvent> stream, {
  Duration timeout = const Duration(seconds: 2),
}) {
  final events = <VoiceEvent>[];
  final done = Completer<void>();
  late StreamSubscription<VoiceEvent> sub;
  sub = stream.listen(
    events.add,
    onDone: done.complete,
    onError: (Object e, StackTrace s) => done.completeError(e, s),
  );
  return done.future
      .timeout(timeout)
      .then((_) => events)
      .whenComplete(sub.cancel);
}

/// Waits until [test] is true, polling the event loop.
Future<void> until(bool Function() test, {int tries = 200}) async {
  for (var i = 0; i < tries; i++) {
    if (test()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  if (!test()) throw StateError('condition never became true');
}

class FakePermissions implements MicPermission {
  /// Results for [status], consumed in order; the last one repeats.
  final List<MicAccess> statusResults = <MicAccess>[];
  final List<MicAccess> requestResults = <MicAccess>[];
  int statusCalls = 0;
  int requestCalls = 0;

  MicAccess _next(List<MicAccess> queue, MicAccess fallback) =>
      queue.isEmpty ? fallback : queue.removeAt(0);

  @override
  Future<MicAccess> status() async {
    statusCalls++;
    return _next(statusResults, MicAccess.granted);
  }

  @override
  Future<MicAccess> request() async {
    requestCalls++;
    return _next(requestResults, MicAccess.granted);
  }
}

class FakeRecognizer implements SpeechRecognizer {
  bool available = true;
  List<String> supported = const ['en_US', 'en_GB', 'fr_FR', 'hi_IN'];

  /// Final text returned by [stop]. An empty string means a final result with
  /// no words; null means the final result has not arrived yet.
  String? stopResult = '';
  List<SpeechGuess>? stopGuesses;
  bool throwOnListen = false;

  String? lastLocale;
  Duration? lastListenFor;
  int initializeCalls = 0;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;

  void Function(SpeechResult result)? onResult;
  void Function(double level)? onLevel;

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    return available;
  }

  @override
  Future<List<String>> languages() async => supported;

  @override
  Future<void> listen({
    required String localeId,
    required void Function(SpeechResult result) onResult,
    void Function(double level)? onLevel,
    Duration? listenFor,
  }) async {
    if (throwOnListen) throw StateError('recognizer failed');
    listenCalls++;
    lastLocale = localeId;
    lastListenFor = listenFor;
    this.onResult = onResult;
    this.onLevel = onLevel;
  }

  /// Test driver: the recognizer heard [text] as its only guess.
  void say(String text, {bool isFinal = false, double? confidence}) =>
      sayGuesses(<SpeechGuess>[
        SpeechGuess(text, confidence: confidence),
      ], isFinal: isFinal);

  /// Test driver: the recognizer heard all [guesses], best first.
  void sayGuesses(List<SpeechGuess> guesses, {bool isFinal = false}) =>
      onResult?.call(SpeechResult(guesses, isFinal: isFinal));

  /// Test driver: a loudness sample.
  void loud(double level) => onLevel?.call(level);

  @override
  Future<SpeechResult?> stop() async {
    stopCalls++;
    final List<SpeechGuess>? guesses = stopGuesses;
    if (guesses != null) {
      return SpeechResult(guesses, isFinal: true);
    }
    final String? text = stopResult;
    if (text == null) return null;
    if (text.isEmpty) {
      return const SpeechResult(<SpeechGuess>[], isFinal: true);
    }
    return SpeechResult(<SpeechGuess>[SpeechGuess(text)], isFinal: true);
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

class FakeSpeaker implements PhoneSpeaker {
  final List<String> spoken = <String>[];
  int stopCalls = 0;

  /// When set, [speak] waits for it — tests can check [stop] mid-utterance.
  Completer<void>? gate;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    await gate?.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    gate?.complete();
  }
}

class FakeRecorder implements VoiceRecorder {
  final StreamController<double> _levels = StreamController<double>.broadcast();

  String? startedPath;
  String? stopResult;
  bool throwOnStart = false;
  bool throwOnStop = false;
  int startCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  bool recording = false;

  /// Test driver: a loudness sample while recording.
  void emitLevel(double level) {
    if (!_levels.isClosed) _levels.add(level);
  }

  @override
  Future<void> start(String path) async {
    if (throwOnStart) throw StateError('no microphone');
    startCalls++;
    startedPath = path;
    recording = true;
  }

  @override
  Future<String?> stop() async {
    if (throwOnStop) throw StateError('stop failed');
    stopCalls++;
    recording = false;
    return stopResult ?? startedPath;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    recording = false;
  }

  @override
  Stream<double> get levels => _levels.stream;

  @override
  bool get isRecording => recording;
}

class FakeClipPlayer implements ClipPlayer {
  String? playedPath;
  int playCalls = 0;
  int stopCalls = 0;

  /// When set, [playFile] waits for it.
  Completer<void>? gate;

  /// The playback in progress, if any. Like the real player, [stop] only
  /// ends a playback that is running; a stop with nothing playing is a no-op.
  Completer<void>? _playing;

  @override
  Future<void> playFile(String path) {
    playCalls++;
    playedPath = path;
    final pending = gate;
    if (pending == null) return Future<void>.value();
    _playing = pending;
    return pending.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    final playing = _playing;
    _playing = null;
    if (playing != null && !playing.isCompleted) playing.complete();
  }
}

/// In-memory [VoiceFiles]; paths look like the real temp files so [sweep]
/// removes stale `aurora_voice_*` entries the same way.
class FakeVoiceFiles implements VoiceFiles {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> deleted = <String>[];
  int _counter = 0;
  int sweepCalls = 0;

  @override
  Future<String> newPath(String extension) async {
    _counter++;
    return '/tmp/aurora_test/aurora_voice_$_counter.$extension';
  }

  @override
  Future<Uint8List> read(String path) async {
    final bytes = files[path];
    if (bytes == null) throw StateError('no such file');
    return bytes;
  }

  @override
  Future<void> write(String path, Uint8List bytes) async {
    files[path] = bytes;
  }

  @override
  Future<void> delete(String path) async {
    files.remove(path);
    deleted.add(path);
  }

  @override
  Future<void> sweep() async {
    sweepCalls++;
    files.removeWhere(
      (path, _) => path.split('/').last.startsWith('aurora_voice_'),
    );
  }
}

class FakeStreamRecorder implements VoiceStreamRecorder {
  StreamController<Uint8List>? _samples;
  final StreamController<double> _levels = StreamController<double>.broadcast();
  bool throwOnStart = false;
  bool throwOnStop = false;
  int startCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  bool recording = false;

  /// Test driver: raw PCM bytes arriving from the microphone.
  void emitSamples(List<int> bytes) {
    final controller = _samples;
    if (controller != null && !controller.isClosed) {
      controller.add(Uint8List.fromList(bytes));
    }
  }

  /// Test driver: a loudness sample while recording.
  void emitLevel(double level) {
    if (!_levels.isClosed) _levels.add(level);
  }

  @override
  Future<Stream<Uint8List>> start() async {
    if (throwOnStart) throw StateError('no microphone');
    startCalls++;
    recording = true;
    _samples = StreamController<Uint8List>();
    return _samples!.stream;
  }

  @override
  Future<void> stop() async {
    if (throwOnStop) throw StateError('stop failed');
    stopCalls++;
    recording = false;
    final controller = _samples;
    _samples = null;
    if (controller != null && !controller.isClosed) await controller.close();
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    recording = false;
    final controller = _samples;
    _samples = null;
    if (controller != null && !controller.isClosed) await controller.close();
  }

  @override
  Stream<double> get levels => _levels.stream;

  @override
  bool get isRecording => recording;
}

/// A scripted live socket: records what was sent and lets tests answer.
class FakeLiveSocket implements VoiceLiveSocket {
  final StreamController<Object> _messages = StreamController<Object>();
  final List<Uint8List> binary = <Uint8List>[];
  final List<String> text = <String>[];
  Uri? uri;
  Map<String, String>? headers;
  int connectCalls = 0;
  int closeCalls = 0;
  bool connected = false;
  bool closed = false;
  Object? connectError;

  /// When set, [connect] waits until it completes.
  Completer<void>? connectGate;

  void emitText(String message) {
    if (!_messages.isClosed) _messages.add(message);
  }

  void emitBytes(List<int> bytes) {
    if (!_messages.isClosed) {
      _messages.add(Uint8List.fromList(bytes));
    }
  }

  void emitError(Object error) {
    if (!_messages.isClosed) _messages.addError(error);
  }

  /// The server ends the connection on its own.
  Future<void> drop() async {
    if (!_messages.isClosed) await _messages.close();
  }

  @override
  Future<void> connect(Uri uri, Map<String, String> headers) async {
    connectCalls++;
    this.uri = uri;
    this.headers = Map<String, String>.of(headers);
    final gate = connectGate;
    if (gate != null) await gate.future;
    final error = connectError;
    if (error != null) throw error;
    connected = true;
  }

  @override
  Future<void> sendBytes(Uint8List bytes) async {
    binary.add(Uint8List.fromList(bytes));
  }

  @override
  Future<void> sendText(String text) async {
    this.text.add(text);
  }

  @override
  Stream<Object> get messages => _messages.stream;

  @override
  Future<void> close() async {
    closeCalls++;
    closed = true;
    if (!_messages.isClosed) await _messages.close();
  }
}

/// A [KeyedVoiceService] that records calls and returns canned results.
class FakeKeyedService implements KeyedVoiceService {
  FakeKeyedService(this._service);

  final VoiceService _service;
  String? transcript = 'hello there';
  Uint8List audio = Uint8List.fromList(const [1, 2, 3]);
  String fileExtension = 'mp3';
  Object? error;
  int transcribeCalls = 0;
  int speakCalls = 0;
  String? lastApiKey;
  String? lastText;

  @override
  VoiceService get service => _service;

  @override
  Future<String> transcribe({
    required http.Client client,
    required String apiKey,
    required Uint8List audio,
    required String fileName,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    transcribeCalls++;
    lastApiKey = apiKey;
    if (error != null) throw error!;
    return transcript ?? '';
  }

  @override
  Future<({Uint8List bytes, String fileExtension})> speak({
    required http.Client client,
    required String apiKey,
    required String text,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    speakCalls++;
    lastApiKey = apiKey;
    lastText = text;
    if (error != null) throw error!;
    return (bytes: audio, fileExtension: fileExtension);
  }
}

/// Wires fakes into the real [PhoneVoice].
PhoneVoice buildPhone({
  FakePermissions? permissions,
  FakeRecognizer? recognizer,
  FakeSpeaker? speaker,
  String deviceLocale = 'en-US',
  Duration silence = const Duration(milliseconds: 60),
  Duration max = const Duration(milliseconds: 400),
  Duration finishWait = const Duration(milliseconds: 800),
}) => PhoneVoice(
  permissions: permissions ?? FakePermissions(),
  recognizer: recognizer ?? FakeRecognizer(),
  speaker: speaker ?? FakeSpeaker(),
  deviceLocale: () => deviceLocale,
  silenceDuration: silence,
  maxDuration: max,
  finishWait: finishWait,
);

/// Wires fakes into [NativeVoicePorts] for a [KeyedVoice].
NativeVoicePorts buildPorts({
  FakePermissions? permissions,
  FakeRecorder? recorder,
  FakeStreamRecorder? streamRecorder,
  VoiceLiveSocket Function()? liveSocket,
  FakeClipPlayer? player,
  FakeVoiceFiles? files,
}) => NativeVoicePorts(
  permissions: permissions ?? FakePermissions(),
  recorder: recorder ?? FakeRecorder(),
  streamRecorder: streamRecorder ?? FakeStreamRecorder(),
  liveSocket: liveSocket ?? FakeLiveSocket.new,
  clipPlayer: player ?? FakeClipPlayer(),
  files: files ?? FakeVoiceFiles(),
  recognizer: FakeRecognizer(),
  speaker: FakeSpeaker(),
);

/// The canned key tests use. Never a real key.
const String kTestKey = 'test-key-0123456789abcdef';
