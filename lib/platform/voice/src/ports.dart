/// The native pieces voice needs, behind small interfaces so tests can fake
/// them: microphone permission, recording, on-device speech recognition,
/// on-device text-to-speech, audio playback and temp files.
library;

import 'dart:typed_data';

/// Coarse microphone-permission state.
enum MicAccess {
  /// Not determined yet, or the platform cannot say.
  unknown,

  /// The user can be asked and may say yes.
  denied,

  granted,

  /// Denied for good; the user must change it in system settings.
  permanentlyDenied,

  /// Blocked by the system or a policy (for example Screen Time). The user
  /// cannot fix it from the app.
  restricted,
}

/// Microphone permission, read and requested on demand.
abstract interface class MicPermission {
  Future<MicAccess> status();

  /// Shows the system prompt when the platform allows asking.
  Future<MicAccess> request();
}

/// Records the microphone to a WAV file: 16 kHz, mono, PCM.
///
/// Implementations fix the encoding; callers only pick a path.
abstract interface class VoiceRecorder {
  /// Starts recording to [path]. Throws when the microphone is unavailable.
  Future<void> start(String path);

  /// Stops and returns the file that was written, or null when nothing was
  /// captured.
  Future<String?> stop();

  /// Stops and throws the partial recording away.
  Future<void> cancel();

  /// Loudness while recording, 0 to 1. May be empty on platforms that cannot
  /// report it; silence timing still applies.
  Stream<double> get levels;

  bool get isRecording;
}

/// Records the microphone as a live stream of raw PCM samples: 16 kHz, mono,
/// 16 bit little endian, with no file header.
abstract interface class VoiceStreamRecorder {
  /// Starts recording and returns the samples as they arrive. Throws when the
  /// microphone is unavailable.
  Future<Stream<Uint8List>> start();

  /// Stops recording. The sample stream ends once the last bytes have arrived.
  Future<void> stop();

  /// Stops and drops the recording.
  Future<void> cancel();

  /// Loudness while recording, 0 to 1. May be empty on platforms that cannot
  /// report it; silence timing still applies.
  Stream<double> get levels;

  bool get isRecording;
}

/// A live speech socket. Text arrives as [String], binary as [Uint8List].
/// A key travels only in [connect]'s headers, never in the address.
abstract interface class VoiceLiveSocket {
  /// Opens the connection. Throws [VoiceCallError] on failure.
  Future<void> connect(Uri uri, Map<String, String> headers);

  /// Sends one binary message. Callers never send an empty message.
  Future<void> sendBytes(Uint8List bytes);

  /// Sends one text message.
  Future<void> sendText(String text);

  /// Messages from the server: text as [String], binary as [Uint8List].
  Stream<Object> get messages;

  /// Closes the connection and releases the message stream.
  Future<void> close();
}

/// One guess from the recognizer. [confidence] is null when the platform does
/// not report one.
final class SpeechGuess {
  const SpeechGuess(this.text, {this.confidence});

  final String text;
  final double? confidence;
}

/// One recognition result: every guess in the recognizer's order, best first,
/// and whether the recognizer considers them final.
final class SpeechResult {
  const SpeechResult(this.guesses, {this.isFinal = false});

  final List<SpeechGuess> guesses;
  final bool isFinal;

  /// The best guess, or an empty string when there are none.
  String get text => guesses.isEmpty ? '' : guesses.first.text;
}

/// On-device speech recognition (the phone's own, no key, no network).
abstract interface class SpeechRecognizer {
  /// Prepares recognition. False when the phone has none.
  Future<bool> initialize();

  /// Locale ids the recognizer supports, like `en_US` or `fr`.
  Future<List<String>> languages();

  /// Starts one recognition pass. [onResult] gets all guesses heard so far,
  /// best first, with confidence where known, and whether they are final.
  /// Partial words still show the first guess. [onLevel] gets loudness 0 to 1
  /// while listening, when the platform can report it.
  Future<void> listen({
    required String localeId,
    required void Function(SpeechResult result) onResult,
    void Function(double level)? onLevel,
    Duration? listenFor,
  });

  /// Ends recognition and returns the final result with all guesses, or null
  /// when the final result has not arrived yet.
  Future<SpeechResult?> stop();

  /// Drops the current recognition without a result.
  Future<void> cancel();
}

/// The phone's own text-to-speech voice.
abstract interface class PhoneSpeaker {
  /// Reads [text] aloud. Returns when the utterance has been queued or
  /// finished, depending on the platform.
  Future<void> speak(String text);

  /// Stops any utterance in progress.
  Future<void> stop();
}

/// Plays a fetched audio file (keyed voice answers).
abstract interface class ClipPlayer {
  /// Plays the file at [path]. The returned future completes when playback
  /// ends; [stop] also ends it.
  Future<void> playFile(String path);

  /// Stops playback and releases [playFile].
  Future<void> stop();
}

/// Temporary files for recordings and fetched answers. Every file is deleted
/// after use; [sweep] removes leftovers from a crash at next start.
abstract interface class VoiceFiles {
  /// A fresh path inside the temp folder for a file with [extension]
  /// (no dot). The file does not exist yet.
  Future<String> newPath(String extension);

  Future<Uint8List> read(String path);

  Future<void> write(String path, Uint8List bytes);

  /// Deletes [path]; missing files are fine.
  Future<void> delete(String path);

  /// Deletes every `aurora_voice_*` file left in the temp folder.
  Future<void> sweep();
}
