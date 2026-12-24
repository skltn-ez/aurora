/// What the Talk screen and the voice code agree on.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/ringer.dart';

export 'src/ringer.dart';

final voiceProvider = Provider<Voice>(
  (ref) => throw UnimplementedError('override voiceProvider'),
);

final ringerModeProvider = Provider<RingerModeReader>(
  (ref) => const MethodChannelRingerMode(),
);

abstract interface class Voice {
  /// Listen once. Emits partial text while the user speaks and ends with one
  /// [Heard] or [VoiceProblem]. Cancelling the subscription stops listening
  /// and drops the recording.
  Stream<VoiceEvent> listen();

  /// The user tapped stop: finish with what was heard so far.
  Future<void> finish();

  /// Read an answer aloud. Starting to listen stops it. Never throws.
  Future<void> speak(String text);

  Future<void> stopSpeaking();
}

sealed class VoiceEvent {
  const VoiceEvent();
}

/// Loudness from 0 to 1, for the moving bars.
final class VoiceLevel extends VoiceEvent {
  const VoiceLevel(this.level);
  final double level;
}

final class PartialWords extends VoiceEvent {
  const PartialWords(this.text);
  final String text;
}

/// The final words. Empty when nothing was said.
final class Heard extends VoiceEvent {
  const Heard(this.text);
  final String text;
}

final class VoiceProblem extends VoiceEvent {
  const VoiceProblem(this.kind, this.message);
  final VoiceProblemKind kind;

  /// Ready to show.
  final String message;
}

enum VoiceProblemKind {
  noPermission,
  permanentlyDenied,
  unavailable,
  offline,
  badKey,
  failed,
}
