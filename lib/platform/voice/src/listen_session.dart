/// The controls [KeyedVoice] uses on one active listen.
library;

abstract interface class KeyedListenSession {
  Future<void> start();

  /// The user tapped stop, or silence or the time limit ran out.
  Future<void> finish();

  /// A newer listen took over: end this stream with what was heard so far.
  void supersede();

  /// The subscription was cancelled: drop everything, no parting event.
  void cancel();
}
