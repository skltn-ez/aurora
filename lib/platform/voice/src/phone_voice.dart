/// The default voice: the phone's own speech recognition and text-to-speech.
/// No key, no network.
library;

import 'dart:async';

import 'package:aurora/platform/voice/src/locale.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/pick_heard.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/voice.dart';

/// How long without a single result or loud moment ends listening.
const Duration kVoiceSilenceDuration = Duration(seconds: 5);

/// The longest one listen may run, even while sound keeps coming.
const Duration kVoiceMaxListenDuration = Duration(seconds: 60);

/// How long finish waits for a final result that arrives just after stop.
const Duration kVoiceFinishWait = Duration(milliseconds: 800);

/// Loudness above which listening counts as hearing the user; below it the
/// silence timer keeps running.
const double kVoiceSpeechLevel = 0.08;

final class PhoneVoice implements Voice {
  PhoneVoice({
    MicPermission? permissions,
    SpeechRecognizer? recognizer,
    PhoneSpeaker? speaker,
    this.deviceLocale,
    this.silenceDuration = kVoiceSilenceDuration,
    this.maxDuration = kVoiceMaxListenDuration,
    this.finishWait = kVoiceFinishWait,
    NativeVoicePorts? native,
  }) : _permissions = permissions,
       _recognizer = recognizer,
       _speaker = speaker,
       _native = native;

  NativeVoicePorts? _native;
  final MicPermission? _permissions;
  final SpeechRecognizer? _recognizer;
  final PhoneSpeaker? _speaker;

  /// The phone's locale as a BCP-47-ish tag like `en-US`. Defaults to the
  /// platform locale; tests pass a fixed one.
  final String Function()? deviceLocale;

  final Duration silenceDuration;
  final Duration maxDuration;
  final Duration finishWait;

  _PhoneListen? _session;

  NativeVoicePorts get _ports => _native ??= NativeVoicePorts();
  MicPermission get _perm => _permissions ?? _ports.permissions;
  SpeechRecognizer get _rec => _recognizer ?? _ports.recognizer;
  PhoneSpeaker get _spk => _speaker ?? _ports.speaker;

  String get _locale => (deviceLocale ?? _ports.deviceLocale)();

  @override
  Stream<VoiceEvent> listen() {
    // Only one listen at a time: the old one ends with what it heard.
    _session?.supersede();
    _session = null;
    unawaited(stopSpeaking());

    late final _PhoneListen session;
    final controller = StreamController<VoiceEvent>(
      onListen: () => unawaited(session.start()),
      onCancel: () => session.cancel(),
    );
    session = _PhoneListen(this, controller);
    _session = session;
    return controller.stream;
  }

  @override
  Future<void> finish() => _session?.finish() ?? Future<void>.value();

  @override
  Future<void> speak(String text) => _spk.speak(text);

  @override
  Future<void> stopSpeaking() => _spk.stop();
}

/// One phone listen: permission, recognizer, partials, silence and finish.
final class _PhoneListen {
  _PhoneListen(this._voice, this._controller);

  final PhoneVoice _voice;
  final StreamController<VoiceEvent> _controller;

  Timer? _silenceTimer;
  Timer? _maxTimer;
  Timer? _finishTimer;
  Completer<void>? _finalWait;
  bool _done = false;
  bool _cancelled = false;
  bool _hasFinal = false;
  List<SpeechGuess> _lastGuesses = const <SpeechGuess>[];
  List<SpeechGuess>? _finalGuesses;
  String _lastPartial = '';

  /// Events may still be sent while [finish] is wrapping up; only an explicit
  /// cancel or a closed controller stops them.
  bool get _open => !_cancelled && !_controller.isClosed;

  void _emit(VoiceEvent event) {
    if (_open) _controller.add(event);
  }

  void _close() {
    if (!_controller.isClosed) unawaited(_controller.close());
  }

  Future<void> start() async {
    try {
      final MicAccess access = await _micAccess();
      if (_cancelled || _done) return;
      if (access != MicAccess.granted) {
        _emit(_problemFor(access));
        _finishNow();
        return;
      }
      final SpeechRecognizer rec = _voice._rec;
      final bool ready = await rec.initialize();
      if (_cancelled || _done) return;
      if (!ready) {
        _emit(
          const VoiceProblem(
            VoiceProblemKind.unavailable,
            'This phone has no speech recognition.',
          ),
        );
        _finishNow();
        return;
      }
      final List<String> languages = await rec.languages();
      if (_cancelled || _done) return;
      final String? locale = pickLocaleId(languages, _voice._locale);
      if (locale == null) {
        _emit(
          const VoiceProblem(
            VoiceProblemKind.unavailable,
            'This phone has no speech recognition.',
          ),
        );
        _finishNow();
        return;
      }
      await rec.listen(
        localeId: locale,
        listenFor: _voice.maxDuration,
        onResult: _onResult,
        onLevel: _onLevel,
      );
      if (_cancelled || _done) return;
      _armTimers();
    } catch (_) {
      if (_open) {
        _emit(
          const VoiceProblem(
            VoiceProblemKind.failed,
            'Voice recognition failed. Try again.',
          ),
        );
      }
      _finishNow();
    }
  }

  /// Reads then asks for the microphone, mapping the result to a problem.
  Future<MicAccess> _micAccess() async {
    MicAccess access = await _voice._perm.status();
    if (access == MicAccess.unknown || access == MicAccess.denied) {
      access = await _voice._perm.request();
    }
    return access;
  }

  VoiceProblem _problemFor(MicAccess access) => switch (access) {
    MicAccess.permanentlyDenied => const VoiceProblem(
      VoiceProblemKind.permanentlyDenied,
      'Microphone access is off. Turn it on for Aurora in system settings.',
    ),
    MicAccess.restricted => const VoiceProblem(
      VoiceProblemKind.unavailable,
      'Microphone access is restricted on this phone.',
    ),
    _ => const VoiceProblem(
      VoiceProblemKind.noPermission,
      'Aurora needs the microphone to hear you.',
    ),
  };

  void _onLevel(double level) {
    if (!_open) return;
    _emit(VoiceLevel(level));
    if (!_done && level >= kVoiceSpeechLevel) _resetSilence();
  }

  void _onResult(SpeechResult result) {
    if (!_open) return;
    if (!_done) _resetSilence();
    final List<SpeechGuess> guesses = <SpeechGuess>[
      for (final SpeechGuess guess in result.guesses)
        if (guess.text.trim().isNotEmpty) guess,
    ];
    if (result.isFinal) {
      _hasFinal = true;
      if (guesses.isNotEmpty) _finalGuesses = guesses;
      _signalFinal();
      return;
    }
    if (guesses.isEmpty) return;
    _lastGuesses = guesses;
    final String first = guesses.first.text.trim();
    if (first != _lastPartial) {
      _lastPartial = first;
      _emit(PartialWords(first));
    }
  }

  void _armTimers() {
    if (_cancelled || _done || _controller.isClosed) return;
    _resetSilence();
    _maxTimer?.cancel();
    _maxTimer = Timer(_voice.maxDuration, finish);
  }

  void _resetSilence() {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_voice.silenceDuration, finish);
  }

  void _signalFinal() {
    final Completer<void>? waiter = _finalWait;
    _finalWait = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }

  Future<void> _waitForFinal() {
    if (_hasFinal || _cancelled) return Future<void>.value();
    final Completer<void> waiter = Completer<void>();
    _finalWait = waiter;
    _finishTimer = Timer(_voice.finishWait, () {
      if (!waiter.isCompleted) waiter.complete();
    });
    return waiter.future.whenComplete(() {
      _finishTimer?.cancel();
      _finishTimer = null;
      if (identical(_finalWait, waiter)) _finalWait = null;
    });
  }

  /// The user tapped stop, or silence/max time ran out.
  Future<void> finish() async {
    if (_done || _cancelled) return;
    _done = true;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    SpeechResult? stopped;
    try {
      stopped = await _voice._rec.stop();
    } catch (_) {
      // Fall through to what was heard so far.
    }
    if (_cancelled) return;
    if (stopped != null) {
      _hasFinal = true;
      if (stopped.guesses.isNotEmpty) {
        final List<SpeechGuess> guesses = <SpeechGuess>[
          for (final SpeechGuess guess in stopped.guesses)
            if (guess.text.trim().isNotEmpty) guess,
        ];
        if (guesses.isNotEmpty) _finalGuesses = guesses;
      }
      _signalFinal();
    }
    await _waitForFinal();
    if (_cancelled) return;
    final List<SpeechGuess> guesses = _finalGuesses ?? _lastGuesses;
    _emit(Heard(pickHeard(guesses).trim()));
    _close();
    if (identical(_voice._session, this)) _voice._session = null;
  }

  /// A newer listen took over: end with what was heard so far.
  void supersede() {
    if (_done || _cancelled) return;
    _done = true;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _finishTimer?.cancel();
    _finishTimer = null;
    _signalFinal();
    _voice._rec.cancel().ignore();
    _emit(Heard(pickHeard(_finalGuesses ?? _lastGuesses).trim()));
    _close();
  }

  /// The subscription was cancelled: drop everything, no parting event.
  void cancel() {
    if (_cancelled || _controller.isClosed) return;
    _cancelled = true;
    _done = true;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _finishTimer?.cancel();
    _finishTimer = null;
    _signalFinal();
    _voice._rec.cancel().ignore();
    _close();
  }

  void _finishNow() {
    _done = true;
    _close();
    if (identical(_voice._session, this)) _voice._session = null;
  }
}
