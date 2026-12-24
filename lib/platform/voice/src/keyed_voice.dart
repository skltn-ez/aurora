/// Voice through the user's own key: OpenAI, ElevenLabs or Deepgram for both
/// hearing and speaking. Any keyed-service failure falls back to [phone]
/// once per request and raises a one-time notice through [onFallbackNotice].
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/deepgram_live.dart';
import 'package:aurora/platform/voice/src/http.dart';
import 'package:aurora/platform/voice/src/keyed_services.dart';
import 'package:aurora/platform/voice/src/listen_session.dart';
import 'package:aurora/platform/voice/src/native.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:http/http.dart' as http;

/// Reads the saved key for [service] from secure storage. Called only when a
/// keyed request actually needs it.
typedef VoiceKeyReader = Future<String?> Function(VoiceService service);

final class KeyedVoice implements Voice {
  KeyedVoice({
    required this.readKey,
    required this.choice,
    required this.transport,
    required this.phone,
    this.onFallbackNotice,
    this.native,
    this.service,
    this.serviceLabel,
    this.requestTimeout = const Duration(seconds: 45),
    this.silenceDuration = kVoiceSilenceDuration,
    this.maxRecordDuration = kVoiceMaxListenDuration,
    this.deepgramFinishWait = kDeepgramFinishWait,
    this.deepgramKeepAlive = kDeepgramKeepAlive,
  });

  /// Name for notices, such as "My server". Null uses the service's name.
  final String? serviceLabel;

  /// Reads the saved key for [choice] from secure storage. Called only when
  /// a keyed request actually needs it.
  final VoiceKeyReader readKey;

  /// The service picked in Settings.
  final VoiceService choice;

  /// The HTTP client used for service calls (tests pass a fake).
  final http.Client transport;

  /// The fallback voice, normally a [PhoneVoice].
  final Voice phone;

  /// One-time notice shown when a keyed request falls back to [phone].
  final void Function(String message)? onFallbackNotice;

  /// Native ports; created lazily so the phone choice never builds them.
  NativeVoicePorts? native;

  /// Test override for the keyed service; null builds the real one.
  final KeyedVoiceService? service;
  KeyedVoiceService? _serviceCache;

  /// Built only for keyed choices; the phone voice never needs one.
  KeyedVoiceService get _service =>
      _serviceCache ??= service ?? keyedServiceFor(choice);

  /// HTTP timeout for one service call.
  final Duration requestTimeout;

  /// Silence that ends a keyed listen (same rule as the phone voice).
  final Duration silenceDuration;

  /// Longest one keyed recording may run.
  final Duration maxRecordDuration;

  /// How long a Deepgram live listen waits after CloseStream for the last
  /// final results.
  final Duration deepgramFinishWait;

  /// How often a quiet Deepgram live connection gets a KeepAlive message.
  final Duration deepgramKeepAlive;

  /// The service's name for messages, like `OpenAI`.
  String get _serviceName =>
      serviceLabel ?? choice.displayName.replaceAll(' voice', '');

  KeyedListenSession? _session;
  bool _fallbackNoticed = false;

  NativeVoicePorts get _ports => native ??= NativeVoicePorts();
  MicPermission get _perm => _ports.permissions;
  VoiceRecorder get _recorder => _ports.recorder;
  ClipPlayer get _player => _ports.clipPlayer;
  VoiceFiles get _files => _ports.files;

  bool get _keyed => choice.needsKey;

  /// A key is optional only for the own service: an empty key means "send
  /// without Authorization". A null key still means the saved service is gone.
  bool get _keyOptional => choice == VoiceService.own;

  @override
  Stream<VoiceEvent> listen() {
    if (!_keyed) return phone.listen();
    unawaited(stopSpeaking());
    _session?.supersede();
    _session = null;

    late final KeyedListenSession session;
    final controller = StreamController<VoiceEvent>(
      onListen: () => unawaited(session.start()),
      onCancel: () => session.cancel(),
    );
    if (choice == VoiceService.deepgram) {
      late final DeepgramLiveListen live;
      live = DeepgramLiveListen(
        _deepgramSetup(controller, () {
          if (identical(_session, live)) _session = null;
        }),
        controller,
      );
      session = live;
    } else {
      session = _KeyedListen(this, controller);
    }
    _session = session;
    return controller.stream;
  }

  DeepgramLiveSetup _deepgramSetup(
    StreamController<VoiceEvent> controller,
    void Function() clearSession,
  ) => DeepgramLiveSetup(
    keyReader: () => readKey(choice),
    missingKeyProblem: () => VoiceProblem(
      VoiceProblemKind.badKey,
      'No $_serviceName key is saved. Add it in Settings or '
      "pick the phone's own voice.",
    ),
    micAccess: _micAccess,
    problemFor: _problemFor,
    recorder: _ports.streamRecorder,
    newSocket: _ports.liveSocket,
    transcribe: (String key, Uint8List wav) => _service.transcribe(
      client: transport,
      apiKey: key,
      audio: wav,
      fileName: 'recording.wav',
      timeout: requestTimeout,
    ),
    phoneStream: phone.listen,
    phoneFinish: phone.finish,
    notice: _notice,
    clearSession: clearSession,
    silenceDuration: silenceDuration,
    maxDuration: maxRecordDuration,
    finishWait: deepgramFinishWait,
    keepAlive: deepgramKeepAlive,
  );

  /// Reads then asks for the microphone, mapping the result to a problem.
  Future<MicAccess> _micAccess() async {
    MicAccess access = await _perm.status();
    if (access == MicAccess.unknown || access == MicAccess.denied) {
      access = await _perm.request();
    }
    return access;
  }

  static VoiceProblem _problemFor(MicAccess access) => switch (access) {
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

  @override
  Future<void> finish() => _session?.finish() ?? phone.finish();

  @override
  Future<void> speak(String text) async {
    if (!_keyed) {
      await phone.speak(text);
      return;
    }
    final String capped = text.length > kVoiceSpeakMaxChars
        ? text.substring(0, kVoiceSpeakMaxChars)
        : text;
    try {
      await stopSpeaking();
      final String? key = await readKey(choice);
      if (key == null || (key.trim().isEmpty && !_keyOptional)) {
        await _fallback(() => phone.speak(capped), missingKey: true);
        return;
      }
      final audio = await _service.speak(
        client: transport,
        apiKey: key,
        text: capped,
        timeout: requestTimeout,
      );
      final String path = await _files.newPath(audio.fileExtension);
      try {
        await _files.write(path, audio.bytes);
        await _player.playFile(path);
      } finally {
        await _files.delete(path);
      }
    } on VoiceCallError {
      await _fallback(() => phone.speak(capped));
    } catch (_) {
      // speak never throws: any failure ends with the phone's voice.
      await _fallback(() => phone.speak(capped));
    }
  }

  @override
  Future<void> stopSpeaking() async {
    await _player.stop();
    await phone.stopSpeaking();
  }

  /// Runs [phoneFallback] once and raises the one-time notice. Used for
  /// speak failures; listen has its own stream-level fallback.
  Future<void> _fallback(
    Future<void> Function() phoneFallback, {
    bool missingKey = false,
  }) async {
    _notice(missingKey);
    await phoneFallback();
  }

  void _notice([bool missingKey = false]) {
    final callback = onFallbackNotice;
    if (callback == null || _fallbackNoticed) return;
    _fallbackNoticed = true;
    callback(
      missingKey
          ? 'No $_serviceName key is saved. Using the phone\'s own voice '
                'instead.'
          : '$_serviceName voice did not work. Using the phone\'s own voice '
                'instead.',
    );
  }
}

/// One keyed listen: record, transcribe, with phone fallback on failure.
final class _KeyedListen implements KeyedListenSession {
  _KeyedListen(this._voice, this._controller);

  final KeyedVoice _voice;
  final StreamController<VoiceEvent> _controller;

  Timer? _silenceTimer;
  Timer? _maxTimer;
  StreamSubscription<double>? _levelSub;
  StreamSubscription<VoiceEvent>? _phoneSub;
  final Completer<void> _cancelSignal = Completer<void>();
  bool _done = false;
  bool _cancelled = false;
  bool _fellBack = false;
  String? _path;
  String _fallbackText = '';

  static const Object _cancelledSentinel = Object();

  bool get _open => !_cancelled && !_controller.isClosed;

  void _emit(VoiceEvent event) {
    if (_open) _controller.add(event);
  }

  void _close() {
    if (!_controller.isClosed) unawaited(_controller.close());
  }

  @override
  Future<void> start() async {
    try {
      final MicAccess access = await _voice._micAccess();
      if (access != MicAccess.granted) {
        _emit(KeyedVoice._problemFor(access));
        _finishNow();
        return;
      }
      await _voice._files.sweep();
      _path = await _voice._files.newPath('wav');
      await _voice._recorder.start(_path!);
      _levelSub = _voice._recorder.levels.listen(_onLevel);
      _resetTimers();
    } catch (_) {
      if (_open) {
        _emit(
          const VoiceProblem(
            VoiceProblemKind.failed,
            'Could not start the microphone. Try again.',
          ),
        );
      }
      await _cleanupRecording();
      _finishNow();
    }
  }

  void _onLevel(double level) {
    if (!_open) return;
    _emit(VoiceLevel(level));
    if (level >= kVoiceSpeechLevel) _resetSilence();
  }

  void _resetTimers() {
    _resetSilence();
    _maxTimer?.cancel();
    _maxTimer = Timer(_voice.maxRecordDuration, () => unawaited(finish()));
  }

  void _resetSilence() {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_voice.silenceDuration, () => unawaited(finish()));
  }

  /// Stop recording and send it. Ends the stream with [Heard] or falls back
  /// to the phone voice.
  @override
  Future<void> finish() async {
    if (_fellBack) {
      // The phone voice is listening now; its finish ends this stream.
      await _voice.phone.finish();
      return;
    }
    if (_done || _cancelled) return;
    _done = true;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _levelSub?.cancel().ignore();
    _levelSub = null;

    String? recorded;
    try {
      recorded = await _voice._recorder.stop();
    } catch (_) {
      recorded = null;
    }
    final String? audioPath = recorded ?? _path;
    _path = null;
    if (audioPath == null) {
      await _fallbackToPhone();
      return;
    }
    try {
      if (_cancelled) return;
      final String? key = await _voice.readKey(_voice.choice);
      if (key == null || (key.trim().isEmpty && !_voice._keyOptional)) {
        _emit(
          VoiceProblem(
            VoiceProblemKind.badKey,
            'No ${_voice._serviceName} key is saved. Add it in Settings or '
            "pick the phone's own voice.",
          ),
        );
        _close();
        _clearSession();
        return;
      }
      final Uint8List audio = await _voice._files.read(audioPath);
      if (_cancelled) return;
      final Object? result = await Future.any<Object?>([
        _voice._service.transcribe(
          client: _voice.transport,
          apiKey: key,
          audio: audio,
          fileName: 'recording.wav',
          timeout: _voice.requestTimeout,
        ),
        _cancelSignal.future.then<Object?>((_) => _cancelledSentinel),
      ]);
      if (identical(result, _cancelledSentinel)) {
        _close();
        _clearSession();
        return;
      }
      _emit(Heard((result as String).trim()));
      _close();
      _clearSession();
    } on VoiceCallError {
      await _fallbackToPhone();
    } catch (_) {
      await _fallbackToPhone();
    } finally {
      await _voice._files.delete(audioPath);
    }
  }

  /// The keyed service failed: tell the user once and let the phone listen
  /// instead, forwarding its events into this stream.
  Future<void> _fallbackToPhone() async {
    if (_fellBack || _cancelled) {
      _close();
      _clearSession();
      return;
    }
    _fellBack = true;
    _voice._notice();
    final Stream<VoiceEvent> phoneStream = _voice.phone.listen();
    _phoneSub = phoneStream.listen(
      (VoiceEvent event) {
        if (event is PartialWords) _fallbackText = event.text;
        if (event is Heard) _fallbackText = event.text;
        _emit(event);
      },
      onDone: () {
        _close();
        _clearSession();
      },
      onError: (_) {
        _close();
        _clearSession();
      },
    );
  }

  /// A newer listen took over: end this stream with what was heard so far.
  /// Works while recording, during the service call and during fallback.
  @override
  void supersede() {
    if (_cancelled || _controller.isClosed) return;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _levelSub?.cancel().ignore();
    _phoneSub?.cancel().ignore();
    if (!_done) _voice._recorder.cancel().ignore();
    _cleanupRecording().ignore();
    _done = true;
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    // _emit needs _open, so send before the cancelled flag would matter —
    // isClosed is still false here.
    _controller.add(Heard(_fallbackText));
    _close();
    _clearSession();
  }

  /// The subscription was cancelled: drop the recording, no parting event.
  /// Works at every stage, including while the service call is in flight.
  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _levelSub?.cancel().ignore();
    _phoneSub?.cancel().ignore();
    if (!_done) _voice._recorder.cancel().ignore();
    _cleanupRecording().ignore();
    _close();
    _clearSession();
  }

  Future<void> _cleanupRecording() async {
    final path = _path;
    _path = null;
    if (path != null) await _voice._files.delete(path);
  }

  void _finishNow() {
    _done = true;
    _close();
    _clearSession();
  }

  void _clearSession() {
    if (identical(_voice._session, this)) _voice._session = null;
  }
}
