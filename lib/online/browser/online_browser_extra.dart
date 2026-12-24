/// Browser-only state the gate screens show beyond [OnlineBrowserState].
library;

/// Whether another tab is already running Aurora online here.
abstract interface class OnlineTabsBrowser {
  bool get heldByAnotherTab;

  /// Fires when [heldByAnotherTab] changes.
  Stream<void> get tabChanges;

  /// Takes the engine over from the other tab.
  Future<void> useHere();
}
