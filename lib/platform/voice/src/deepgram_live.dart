/// Live words from Deepgram: audio streams to a WebSocket while the person
/// speaks, and partial words show as they arrive. Every sample is kept in
/// memory so a failed or silent live connection can still be sent to the
/// recorded endpoint without losing anything that was said.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aurora/platform/voice/src/listen_session.dart';
import 'package:aurora/platform/voice/src/phone_voice.dart';
import 'package:aurora/platform/voice/src/ports.dart';
import 'package:aurora/platform/voice/voice.dart';

/// Deepgram's live endpoint for 16 kHz mono linear16 audio. The host is fixed
/// here; callers only add the Authorization header.
final Uri kDeepgramLiveUri = Uri.parse(
  'wss://api.deepgram.com/v1/listen'
  '?model=nova-3&language=multi&smart_format=true&interim_results=true'
  '&encoding=linear16&sample_rate=16000&channels=1&endpointing=100',
);

/// How long finish waits for the last final results after CloseStream.
const Duration kDeepgramFinishWait = Duration(seconds: 3);

/// How often a quiet connection gets a KeepAlive text message.
const Duration kDeepgramKeepAlive = Duration(seconds: 4);

/// 100 ms of 16 kHz mono 16 bit samples: the smallest audio message sent.
const int kDeepgramChunkBytes = 3200;

/// 60 seconds of 16 kHz mono 16 bit samples: the most kept in memory.
const int kDeepgramMaxSampleBytes = 1920000;

/// Deepgram's kept-alive text message.
const String kDeepgramKeepAliveMessage = '{"type":"KeepAlive"}';

/// Deepgram's end-of-audio text message.
const String kDeepgramCloseStreamMessage = '{"type":"CloseStream"}';

/// What one live listen needs from [KeyedVoice], in one place.
final class DeepgramLiveSetup {
  const DeepgramLiveSetup({
    required this.keyReader,
    required this.missingKeyProblem,
    required this.micAccess,
    required this.problemFor,
    required this.recorder,
    required this.newSocket,
    required this.transcribe,
    required this.phoneStream,
    required this.phoneFinish,
    required this.notice,
    required this.clearSession,
    required this.silenceDuration,
    required this.maxDuration,
    this.finishWait = kDeepgramFinishWait,
    this.keepAlive = kDeepgramKeepAlive,
  });

  final Future<String?> Function() keyReader;
  final VoiceProblem Function() missingKeyProblem;
  final Future<MicAccess> Function() micAccess;
  final VoiceProblem Function(MicAccess access) problemFor;
  final VoiceStreamRecorder recorder;
  final VoiceLiveSocket Function() newSocket;
  final Future<String> Function(String apiKey, Uint8List wav) transcribe;
  final Stream<VoiceEvent> Function() phoneStream;
  final Future<void> Function() phoneFinish;
  final void Function() notice;
  final void Function() clearSession;
  final Duration silenceDuration;
  final Duration maxDuration;
  final Duration finishWait;
  final Duration keepAlive;
}

/// One Deepgram live listen.
final class DeepgramLiveListen implements KeyedListenSession {
  DeepgramLiveListen(this._setup, this._controller);

  final DeepgramLiveSetup _setup;
  final StreamController<VoiceEvent> _controller;

  Timer? _silenceTimer;
  Timer? _maxTimer;
  Timer? _keepAliveTimer;
  Timer? _finishTimer;
  StreamSubscription<Uint8List>? _recorderSub;
  StreamSubscription<double>? _levelSub;
  StreamSubscription<Object>? _socketSub;
  StreamSubscription<VoiceEvent>? _phoneSub;
  VoiceLiveSocket? _socket;
  final Completer<void> _cancelSignal = Completer<void>();
  Completer<void>? _closeWait;

  final BytesBuilder _unsent = BytesBuilder(copy: false);
  final List<int> _samples = <int>[];
  final List<String> _finals = <String>[];

  String _interim = '';
  String _lastPartial = '';
  String _fallbackText = '';
  String? _key;

  bool _done = false;
  bool _cancelled = false;
  bool _recording = false;
  bool _connected = false;
  bool _closing = false;
  bool _liveFailed = false;
  bool _loud = false;
  bool _timedOut = false;
  bool _fellBack = false;
  bool _signedOff = false;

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
      final String? key = await _setup.keyReader();
      if (_cancelled) return;
      if (key == null || key.trim().isEmpty) {
        _emit(_setup.missingKeyProblem());
        _finishNow();
        return;
      }
      _key = key;

      final MicAccess access = await _setup.micAccess();
      if (_cancelled) return;
      if (access != MicAccess.granted) {
        _emit(_setup.problemFor(access));
        _finishNow();
        return;
      }

      final Stream<Uint8List> samples;
      try {
        samples = await _setup.recorder.start();
      } catch (_) {
        if (_open) {
          _emit(
            const VoiceProblem(
              VoiceProblemKind.failed,
              'Could not start the microphone. Try again.',
            ),
          );
        }
        _finishNow();
        return;
      }
      if (_cancelled) {
        _setup.recorder.cancel().ignore();
        return;
      }
      _recording = true;
      _recorderSub = samples.listen(
        _onSamples,
        onError: (Object _, StackTrace _) => unawaited(finish()),
      );
      _levelSub = _setup.recorder.levels.listen(_onLevel);
      _resetTimers();
      unawaited(_connect(key));
    } catch (_) {
      if (_open) {
        _emit(
          const VoiceProblem(
            VoiceProblemKind.failed,
            'Could not start the microphone. Try again.',
          ),
        );
      }
      await _dropRecording();
      _finishNow();
    }
  }

  Future<void> _connect(String key) async {
    final VoiceLiveSocket socket = _setup.newSocket();
    _socket = socket;
    _socketSub = socket.messages.listen(
      _onMessage,
      onError: (Object _, StackTrace _) => _onSocketLost(),
      onDone: _onSocketDone,
    );
    try {
      await socket.connect(kDeepgramLiveUri, <String, String>{
        'Authorization': 'Token $key',
      });
    } catch (_) {
      if (!_cancelled) _onSocketLost();
      return;
    }
    if (_cancelled || _done || _liveFailed) {
      // The listen ended while this was still opening, so it is no longer
      // [_socket] and has to be closed here.
      await _closeSocket();
      try {
        await socket.close();
      } catch (_) {
        // Already gone.
      }
      return;
    }
    _connected = true;
    _keepAliveTimer = Timer.periodic(_setup.keepAlive, (_) {
      if (_connected && !_closing && !_cancelled && !_liveFailed) {
        _sendText(kDeepgramKeepAliveMessage);
      }
    });
    _flushUnsent();
  }

  void _onSamples(Uint8List bytes) {
    if (_cancelled || bytes.isEmpty) return;
    _keepSamples(bytes);
    if (_liveFailed) return;
    _unsent.add(bytes);
    if (_connected && !_closing) _flushUnsent();
  }

  void _keepSamples(Uint8List bytes) {
    _samples.addAll(bytes);
    final int over = _samples.length - kDeepgramMaxSampleBytes;
    if (over > 0) {
      final int drop = over + (over.isOdd ? 1 : 0);
      _samples.removeRange(0, drop.clamp(0, _samples.length));
    }
    _checkLoud(bytes);
  }

  void _checkLoud(Uint8List bytes) {
    if (_loud) return;
    final int count = bytes.length ~/ 2;
    if (count == 0) return;
    final ByteData view = ByteData.sublistView(bytes);
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      final double sample = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += sample * sample;
    }
    final double rms = math.sqrt(sum / count);
    if (rms >= kVoiceSpeechLevel) _loud = true;
  }

  void _flushUnsent() {
    if (!_connected || _liveFailed || _cancelled) return;
    if (_unsent.length < kDeepgramChunkBytes) return;
    final Uint8List all = _unsent.takeBytes();
    var offset = 0;
    while (all.length - offset >= kDeepgramChunkBytes) {
      _sendBytes(
        Uint8List.sublistView(all, offset, offset + kDeepgramChunkBytes),
      );
      offset += kDeepgramChunkBytes;
    }
    if (offset < all.length) {
      _unsent.add(Uint8List.sublistView(all, offset));
    }
  }

  void _flushAllUnsent() {
    if (!_connected || _liveFailed || _cancelled) return;
    final Uint8List all = _unsent.takeBytes();
    if (all.isNotEmpty) _sendBytes(all);
  }

  void _sendBytes(Uint8List bytes) {
    if (bytes.isEmpty) return;
    final VoiceLiveSocket? socket = _socket;
    if (socket == null) return;
    unawaited(() async {
      try {
        await socket.sendBytes(bytes);
      } catch (_) {
        _onSocketLost();
      }
    }());
  }

  void _sendText(String text) {
    final VoiceLiveSocket? socket = _socket;
    if (socket == null) return;
    unawaited(() async {
      try {
        await socket.sendText(text);
      } catch (_) {
        _onSocketLost();
      }
    }());
  }

  void _onLevel(double level) {
    if (!_open) return;
    _emit(VoiceLevel(level));
    if (level >= kVoiceSpeechLevel) {
      _loud = true;
      _resetSilence();
    }
  }

  void _onMessage(Object message) {
    if (_cancelled || message is! String) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (decoded is! Map) return;
    switch (decoded['type']) {
      case 'Results':
        _onResults(decoded);
      case 'Metadata':
        if (_closing) _finishCloseWait();
      case 'Error':
        _onSocketLost();
      default:
        break;
    }
  }

  void _onResults(Map<dynamic, dynamic> message) {
    final Object? channel = message['channel'];
    if (channel is! Map) return;
    final Object? alternatives = channel['alternatives'];
    if (alternatives is! List || alternatives.isEmpty) return;
    final Object? first = alternatives.first;
    if (first is! Map) return;
    final Object? raw = first['transcript'];
    final String transcript = raw is String ? raw.trim() : '';
    final bool isFinal = message['is_final'] == true;
    if (isFinal) {
      if (transcript.isNotEmpty) _finals.add(transcript);
      _interim = '';
    } else {
      _interim = transcript;
    }
    _emitPartialIfChanged();
  }

  String get _wordsSoFar =>
      <String>[..._finals, if (_interim.isNotEmpty) _interim].join(' ');

  void _emitPartialIfChanged() {
    final String text = _wordsSoFar;
    if (text == _lastPartial) return;
    _lastPartial = text;
    _emit(PartialWords(text));
    if (text.isNotEmpty) _resetSilence();
  }

  void _onSocketLost() {
    if (_cancelled || _liveFailed) return;
    _liveFailed = true;
    _connected = false;
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
    _finishCloseWait();
    _closeSocket().ignore();
  }

  void _onSocketDone() {
    if (_cancelled) return;
    _connected = false;
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
    if (_closing) {
      _finishCloseWait();
    } else {
      _liveFailed = true;
    }
  }

  void _finishCloseWait() {
    final Completer<void>? waiter = _closeWait;
    _closeWait = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }

  void _resetTimers() {
    _resetSilence();
    _maxTimer?.cancel();
    _maxTimer = Timer(_setup.maxDuration, () => unawaited(finish()));
  }

  void _resetSilence() {
    if (_done || _cancelled) return;
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_setup.silenceDuration, () => unawaited(finish()));
  }

  Future<void> _stopRecording() async {
    _levelSub?.cancel().ignore();
    _levelSub = null;
    try {
      await _setup.recorder.stop();
    } catch (_) {
      // The samples already kept are still enough to send.
    }
    await _recorderSub?.cancel();
    _recorderSub = null;
    _recording = false;
  }

  @override
  Future<void> finish() async {
    if (_fellBack) {
      await _setup.phoneFinish();
      return;
    }
    if (_done || _cancelled) return;
    _done = true;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
    await _stopRecording();
    if (_cancelled) return;

    var useRecorded = _liveFailed || !_connected;
    if (_connected && !_liveFailed) {
      _closing = true;
      _flushAllUnsent();
      _sendText(kDeepgramCloseStreamMessage);
      final bool settled = await _waitClose();
      if (_cancelled) return;
      if (!settled || _liveFailed) useRecorded = true;
    }
    await _closeSocket();
    if (_cancelled) return;

    final String liveText = _wordsSoFar.trim();
    if (!useRecorded && liveText.isEmpty && _loud) useRecorded = true;
    if (!useRecorded) {
      _emitHeardAndClose(liveText);
      return;
    }

    final Uint8List? wav = _wavBytes();
    if (wav != null && _key != null) {
      try {
        final Object? result = await Future.any<Object?>([
          _setup.transcribe(_key!, wav),
          _cancelSignal.future.then<Object?>((_) => _cancelledSentinel),
        ]);
        if (_cancelled || identical(result, _cancelledSentinel)) return;
        _emitHeardAndClose((result as String).trim());
        return;
      } catch (_) {
        // The recorded way failed too; keep whichever words we have.
      }
    }
    if (_cancelled) return;
    if (liveText.isNotEmpty) {
      _emitHeardAndClose(liveText);
      return;
    }
    await _fallbackToPhone();
  }

  Future<bool> _waitClose() {
    final Completer<void> waiter = Completer<void>();
    _closeWait = waiter;
    _finishTimer?.cancel();
    _finishTimer = Timer(_setup.finishWait, () {
      if (!waiter.isCompleted) {
        _timedOut = true;
        waiter.complete();
      }
    });
    return waiter.future.then((_) {
      _finishTimer?.cancel();
      _finishTimer = null;
      if (identical(_closeWait, waiter)) _closeWait = null;
      return !_timedOut;
    });
  }

  Uint8List? _wavBytes() {
    if (_samples.isEmpty) return null;
    final int dataLength = _samples.length - (_samples.length.isOdd ? 1 : 0);
    if (dataLength <= 0) return null;
    final Uint8List bytes = Uint8List(44 + dataLength);
    final ByteData view = ByteData.sublistView(bytes);
    bytes.setRange(0, 4, ascii.encode('RIFF'));
    view.setUint32(4, 36 + dataLength, Endian.little);
    bytes.setRange(8, 12, ascii.encode('WAVE'));
    bytes.setRange(12, 16, ascii.encode('fmt '));
    view.setUint32(16, 16, Endian.little);
    view.setUint16(20, 1, Endian.little);
    view.setUint16(22, 1, Endian.little);
    view.setUint32(24, 16000, Endian.little);
    view.setUint32(28, 32000, Endian.little);
    view.setUint16(32, 2, Endian.little);
    view.setUint16(34, 16, Endian.little);
    bytes.setRange(36, 40, ascii.encode('data'));
    view.setUint32(40, dataLength, Endian.little);
    bytes.setRange(44, 44 + dataLength, _samples);
    return bytes;
  }

  void _emitHeardAndClose(String text) {
    if (_signedOff || _cancelled) return;
    _signedOff = true;
    _emit(Heard(text));
    _close();
    _clearSession();
  }

  Future<void> _fallbackToPhone() async {
    if (_fellBack || _cancelled) {
      _close();
      _clearSession();
      return;
    }
    _fellBack = true;
    _setup.notice();
    _phoneSub = _setup.phoneStream().listen(
      (VoiceEvent event) {
        if (event is PartialWords) _fallbackText = event.text;
        if (event is Heard) _fallbackText = event.text;
        _emit(event);
      },
      onDone: () {
        _close();
        _clearSession();
      },
      onError: (Object _) {
        _close();
        _clearSession();
      },
    );
  }

  Future<void> _dropRecording() async {
    _levelSub?.cancel().ignore();
    _levelSub = null;
    _recorderSub?.cancel().ignore();
    _recorderSub = null;
    try {
      await _setup.recorder.cancel();
    } catch (_) {
      // Nothing else to release.
    }
    _recording = false;
  }

  Future<void> _closeSocket() async {
    final VoiceLiveSocket? socket = _socket;
    if (socket == null) return;
    _socket = null;
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      await socket.close();
    } catch (_) {
      // The socket is already gone.
    }
  }

  @override
  void supersede() {
    if (_cancelled || _controller.isClosed) return;
    final String words = _fellBack ? _fallbackText : _wordsSoFar;
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _keepAliveTimer?.cancel();
    _finishTimer?.cancel();
    _finishCloseWait();
    _levelSub?.cancel().ignore();
    _recorderSub?.cancel().ignore();
    _phoneSub?.cancel().ignore();
    if (_recording) {
      _setup.recorder.cancel().ignore();
      _recording = false;
    }
    _closeSocket().ignore();
    _samples.clear();
    _unsent.clear();
    _done = true;
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    _controller.add(Heard(words.trim()));
    _close();
    _clearSession();
  }

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    _silenceTimer?.cancel();
    _maxTimer?.cancel();
    _keepAliveTimer?.cancel();
    _finishTimer?.cancel();
    _finishCloseWait();
    _levelSub?.cancel().ignore();
    _recorderSub?.cancel().ignore();
    _phoneSub?.cancel().ignore();
    if (_recording) {
      _setup.recorder.cancel().ignore();
      _recording = false;
    }
    _closeSocket().ignore();
    _samples.clear();
    _unsent.clear();
    _close();
    _clearSession();
  }

  void _finishNow() {
    _done = true;
    _signedOff = true;
    _close();
    _clearSession();
  }

  void _clearSession() {
    _setup.clearSession();
  }
}
