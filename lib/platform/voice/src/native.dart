/// The real implementations of the voice ports, over package:record,
/// package:speech_to_text, package:flutter_tts, package:audioplayers,
/// package:permission_handler, dart:io and package:path_provider.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'http.dart';
import 'ports.dart';

/// Everything [PhoneVoice] and [KeyedVoice] need from the platform, in one
/// place so tests can substitute fakes for any part.
final class NativeVoicePorts {
  NativeVoicePorts({
    MicPermission? permissions,
    SpeechRecognizer? recognizer,
    PhoneSpeaker? speaker,
    VoiceRecorder? recorder,
    VoiceStreamRecorder? streamRecorder,
    VoiceLiveSocket Function()? liveSocket,
    ClipPlayer? clipPlayer,
    VoiceFiles? files,
    String Function()? deviceLocale,
  }) : permissions = permissions ?? PermissionHandlerMic(),
       recognizer = recognizer ?? SpeechToTextRecognizer(),
       speaker = speaker ?? FlutterTtsSpeaker(),
       recorder = recorder ?? PackageRecorder(),
       _streamRecorderPort = streamRecorder,
       _liveSocketFactory = liveSocket,
       clipPlayer = clipPlayer ?? AudioplayersClip(),
       files = files ?? PathVoiceFiles(),
       deviceLocale = deviceLocale ?? _platformLocale;

  final MicPermission permissions;
  final SpeechRecognizer recognizer;
  final PhoneSpeaker speaker;
  final VoiceRecorder recorder;
  final VoiceStreamRecorder? _streamRecorderPort;
  final VoiceLiveSocket Function()? _liveSocketFactory;
  final ClipPlayer clipPlayer;
  final VoiceFiles files;
  final String Function() deviceLocale;

  /// Built lazily: only a Deepgram live listen needs one.
  VoiceStreamRecorder get streamRecorder =>
      _streamRecorderPort ??
      (_defaultStreamRecorder ??= PackageStreamRecorder());
  PackageStreamRecorder? _defaultStreamRecorder;

  /// Builds a fresh live socket for each listen; built lazily.
  VoiceLiveSocket Function() get liveSocket =>
      _liveSocketFactory ?? IoVoiceLiveSocket.new;
}

String _platformLocale() {
  final locale = PlatformDispatcher.instance.locale;
  final country = locale.countryCode;
  return country == null || country.isEmpty
      ? locale.languageCode
      : '${locale.languageCode}-$country';
}

/// permission_handler's microphone permission.
final class PermissionHandlerMic implements MicPermission {
  const PermissionHandlerMic();

  @override
  Future<MicAccess> status() async => _map(await Permission.microphone.status);

  @override
  Future<MicAccess> request() async =>
      _map(await Permission.microphone.request());

  static MicAccess _map(PermissionStatus status) => switch (status) {
    PermissionStatus.granted => MicAccess.granted,
    PermissionStatus.denied => MicAccess.denied,
    PermissionStatus.permanentlyDenied => MicAccess.permanentlyDenied,
    PermissionStatus.restricted => MicAccess.restricted,
    _ => MicAccess.unknown,
  };
}

/// package:record writing 16 kHz mono WAV.
final class PackageRecorder implements VoiceRecorder {
  PackageRecorder([AudioRecorder? recorder])
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  StreamSubscription<Amplitude>? _levelsSub;
  final StreamController<double> _levels = StreamController<double>.broadcast();
  bool _recording = false;

  static const RecordConfig _config = RecordConfig(
    encoder: AudioEncoder.wav,
    sampleRate: 16000,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
  );

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levels => _levels.stream;

  @override
  Future<void> start(String path) async {
    await _recorder.start(_config, path: path);
    _recording = true;
    await _levelsSub?.cancel();
    _levelsSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((Amplitude a) {
          // dBFS roughly -60 (silence) to 0 (loud). Normalise to 0..1.
          final double level = ((a.max + 60) / 60).clamp(0.0, 1.0);
          if (!_levels.isClosed) _levels.add(level);
        });
  }

  @override
  Future<String?> stop() async {
    _recording = false;
    await _levelsSub?.cancel();
    _levelsSub = null;
    return _recorder.stop();
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    await _levelsSub?.cancel();
    _levelsSub = null;
    await _recorder.cancel();
  }
}

/// package:record streaming 16 kHz mono 16 bit PCM samples.
final class PackageStreamRecorder implements VoiceStreamRecorder {
  PackageStreamRecorder([AudioRecorder? recorder])
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  final StreamController<double> _levels = StreamController<double>.broadcast();
  StreamSubscription<Uint8List>? _sub;
  StreamController<Uint8List>? _out;
  Completer<void>? _ended;
  bool _recording = false;

  static const RecordConfig _config = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 16000,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
  );

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levels => _levels.stream;

  @override
  Future<Stream<Uint8List>> start() async {
    final Stream<Uint8List> source = await _recorder.startStream(_config);
    final StreamController<Uint8List> out = StreamController<Uint8List>();
    final Completer<void> ended = Completer<void>();
    _out = out;
    _ended = ended;
    _recording = true;
    _sub = source.listen(
      (Uint8List bytes) {
        if (bytes.isEmpty) return;
        if (!out.isClosed) out.add(bytes);
        _emitLevel(bytes);
      },
      onError: (Object error, StackTrace stack) {
        if (!out.isClosed) out.addError(error, stack);
      },
      onDone: () {
        _recording = false;
        if (!ended.isCompleted) ended.complete();
        if (!out.isClosed) out.close();
      },
    );
    return out.stream;
  }

  /// Level as the WAV recorder's amplitude reported it: 0 at -60 dBFS, 1 at
  /// full scale, computed from the raw samples.
  void _emitLevel(Uint8List bytes) {
    final int count = bytes.length ~/ 2;
    if (count == 0 || _levels.isClosed) return;
    final ByteData view = ByteData.sublistView(bytes);
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      final double sample = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += sample * sample;
    }
    final double rms = math.sqrt(sum / count);
    final double db = rms <= 0.000001 ? -60.0 : 20 * math.log(rms) / math.ln10;
    _levels.add(((db + 60) / 60).clamp(0.0, 1.0));
  }

  @override
  Future<void> stop() async {
    if (!_recording) return;
    _recording = false;
    try {
      await _recorder.stop();
    } finally {
      final Completer<void>? ended = _ended;
      if (ended != null) {
        await ended.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
      }
      await _sub?.cancel();
      _sub = null;
      final StreamController<Uint8List>? out = _out;
      _out = null;
      _ended = null;
      if (out != null && !out.isClosed) await out.close();
    }
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    await _sub?.cancel();
    _sub = null;
    final StreamController<Uint8List>? out = _out;
    _out = null;
    _ended = null;
    if (out != null && !out.isClosed) await out.close();
    await _recorder.cancel();
  }
}

/// dart:io WebSocket for Deepgram live listening. The key travels only in the
/// Authorization header; failures become sanitized [VoiceCallError]s.
final class IoVoiceLiveSocket implements VoiceLiveSocket {
  final StreamController<Object> _messages =
      StreamController<Object>.broadcast();
  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;

  @override
  Stream<Object> get messages => _messages.stream;

  @override
  Future<void> connect(Uri uri, Map<String, String> headers) async {
    try {
      final WebSocket socket = await WebSocket.connect(
        uri.toString(),
        headers: headers,
      ).timeout(const Duration(seconds: 5));
      _socket = socket;
      _sub = socket.listen(
        (Object? data) {
          if (_messages.isClosed) return;
          if (data is String) {
            _messages.add(data);
          } else if (data is List<int>) {
            _messages.add(Uint8List.fromList(data));
          }
        },
        onError: (Object _, StackTrace _) {
          if (!_messages.isClosed) {
            _messages.addError(
              const VoiceCallError(VoiceCallErrorKind.offline),
            );
          }
        },
        onDone: () {
          _socket = null;
          if (!_messages.isClosed) _messages.close();
        },
      );
    } on WebSocketException catch (error) {
      throw VoiceCallError(
        error.httpStatusCode == 401 || error.httpStatusCode == 403
            ? VoiceCallErrorKind.badKey
            : VoiceCallErrorKind.offline,
      );
    } on SocketException {
      throw const VoiceCallError(VoiceCallErrorKind.offline);
    } on TimeoutException {
      throw const VoiceCallError(VoiceCallErrorKind.offline);
    } on HandshakeException {
      throw const VoiceCallError(VoiceCallErrorKind.offline);
    } catch (_) {
      throw const VoiceCallError(VoiceCallErrorKind.failed);
    }
  }

  @override
  Future<void> sendBytes(Uint8List bytes) async {
    final WebSocket? socket = _socket;
    if (socket == null || bytes.isEmpty) return;
    try {
      socket.add(bytes);
    } catch (_) {
      throw const VoiceCallError(VoiceCallErrorKind.offline);
    }
  }

  @override
  Future<void> sendText(String text) async {
    final WebSocket? socket = _socket;
    if (socket == null) return;
    try {
      socket.add(text);
    } catch (_) {
      throw const VoiceCallError(VoiceCallErrorKind.offline);
    }
  }

  @override
  Future<void> close() async {
    final WebSocket? socket = _socket;
    _socket = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await socket?.close();
    } catch (_) {
      // Closing a dropped socket is already done.
    }
    if (!_messages.isClosed) await _messages.close();
  }
}

/// package:speech_to_text, the phone's own recognizer.
final class SpeechToTextRecognizer implements SpeechRecognizer {
  SpeechToTextRecognizer([stt.SpeechToText? speech])
    : _speech = speech ?? stt.SpeechToText();

  final stt.SpeechToText _speech;
  SpeechResult? _lastFinal;

  @override
  Future<bool> initialize() => _speech.initialize();

  @override
  Future<List<String>> languages() async =>
      (await _speech.locales()).map((l) => l.localeId).toList();

  @override
  Future<void> listen({
    required String localeId,
    required void Function(SpeechResult result) onResult,
    void Function(double level)? onLevel,
    Duration? listenFor,
  }) {
    _lastFinal = null;
    return _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        localeId: localeId,
        listenFor: listenFor,
      ),
      onSoundLevelChange: onLevel == null
          ? null
          : (double db) {
              // dBFS roughly -60 (silence) to 0 (loud). Normalise to 0..1.
              onLevel(((db + 60) / 60).clamp(0.0, 1.0));
            },
      onResult: (result) {
        final List<SpeechGuess> guesses = <SpeechGuess>[];
        for (final alternate in result.alternates) {
          final String text = alternate.recognizedWords;
          if (text.trim().isEmpty) continue;
          guesses.add(
            SpeechGuess(
              text,
              confidence: _knownConfidence(alternate.confidence),
            ),
          );
        }
        final String best = result.recognizedWords;
        if (best.trim().isNotEmpty) {
          if (guesses.isEmpty) {
            guesses.add(
              SpeechGuess(
                best,
                confidence: _knownConfidence(result.confidence),
              ),
            );
          } else if (guesses.first.text.trim() != best.trim()) {
            guesses.insert(
              0,
              SpeechGuess(
                best,
                confidence: _knownConfidence(result.confidence),
              ),
            );
          }
        }
        final SpeechResult mapped = SpeechResult(
          guesses,
          isFinal: result.finalResult,
        );
        if (mapped.isFinal) _lastFinal = mapped;
        onResult(mapped);
      },
    );
  }

  /// speech_to_text uses 0 (or a negative value) when no confidence is known.
  static double? _knownConfidence(double value) => value > 0 ? value : null;

  /// speech_to_text 7 `stop` returns void; the final result arrives through
  /// the listen callback, kept in [_lastFinal].
  @override
  Future<SpeechResult?> stop() async {
    await _speech.stop();
    return _lastFinal;
  }

  @override
  Future<void> cancel() async {
    _lastFinal = null;
    await _speech.cancel();
  }
}

/// package:flutter_tts, the phone's own voice.
final class FlutterTtsSpeaker implements PhoneSpeaker {
  FlutterTtsSpeaker([FlutterTts? tts]) : _tts = tts ?? FlutterTts() {
    // Reading aloud needs the end of one answer before the next starts, and
    // the microphone must wait until speaking has really stopped.
    unawaited(_tts.awaitSpeakCompletion(true));
  }

  final FlutterTts _tts;

  @override
  Future<void> speak(String text) async {
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();
}

/// package:audioplayers playing a fetched audio file.
final class AudioplayersClip implements ClipPlayer {
  AudioplayersClip([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  Completer<void>? _active;
  StreamSubscription<void>? _doneSub;

  @override
  Future<void> playFile(String path) {
    // A new clip replaces the old one.
    _finishActive();
    final Completer<void> done = Completer<void>();
    _active = done;
    _doneSub = _player.onPlayerComplete.listen((_) => _finishActive());
    unawaited(
      _player.play(DeviceFileSource(path)).catchError((Object _) {
        _finishActive();
      }),
    );
    return done.future;
  }

  @override
  Future<void> stop() async {
    _finishActive();
    await _player.stop();
  }

  void _finishActive() {
    final active = _active;
    _active = null;
    unawaited(_doneSub?.cancel());
    _doneSub = null;
    if (active != null && !active.isCompleted) active.complete();
  }
}

/// Temp files under the app's temporary directory.
final class PathVoiceFiles implements VoiceFiles {
  PathVoiceFiles({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  int _counter = 0;

  static const String _prefix = 'aurora_voice_';

  Future<Directory> _dir() async {
    final dir = await getTemporaryDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<String> newPath(String extension) async {
    final dir = await _dir();
    _counter++;
    final name =
        '$_prefix${_now().millisecondsSinceEpoch}_$_counter.$extension';
    return '${dir.path}${Platform.pathSeparator}$name';
  }

  @override
  Future<Uint8List> read(String path) => File(path).readAsBytes();

  @override
  Future<void> write(String path, Uint8List bytes) =>
      File(path).writeAsBytes(bytes, flush: true);

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> sweep() async {
    final dir = await _dir();
    await for (final entity in dir.list()) {
      if (entity is File && entity.uri.pathSegments.last.startsWith(_prefix)) {
        try {
          await entity.delete();
        } on FileSystemException {
          // Leftovers are harmless; try again next start.
        }
      }
    }
  }
}
