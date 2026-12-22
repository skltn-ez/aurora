/// The real implementations of the voice ports, over package:record,
/// package:speech_to_text, package:flutter_tts, package:audioplayers,
/// package:permission_handler, dart:io and package:path_provider.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'ports.dart';

/// Everything [PhoneVoice] and [KeyedVoice] need from the platform, in one
/// place so tests can substitute fakes for any part.
final class NativeVoicePorts {
  NativeVoicePorts({
    MicPermission? permissions,
    SpeechRecognizer? recognizer,
    PhoneSpeaker? speaker,
    VoiceRecorder? recorder,
    ClipPlayer? clipPlayer,
    VoiceFiles? files,
    String Function()? deviceLocale,
  }) : permissions = permissions ?? PermissionHandlerMic(),
       recognizer = recognizer ?? SpeechToTextRecognizer(),
       speaker = speaker ?? FlutterTtsSpeaker(),
       recorder = recorder ?? PackageRecorder(),
       clipPlayer = clipPlayer ?? AudioplayersClip(),
       files = files ?? PathVoiceFiles(),
       deviceLocale = deviceLocale ?? _platformLocale;

  final MicPermission permissions;
  final SpeechRecognizer recognizer;
  final PhoneSpeaker speaker;
  final VoiceRecorder recorder;
  final ClipPlayer clipPlayer;
  final VoiceFiles files;
  final String Function() deviceLocale;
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
  FlutterTtsSpeaker([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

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
