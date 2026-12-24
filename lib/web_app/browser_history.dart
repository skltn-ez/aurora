/// Browser history and the address hash, behind a tiny interface so tests
/// can run without a browser.
library;

import 'browser_history_stub.dart'
    if (dart.library.js_interop) 'browser_history_web.dart'
    as impl;

abstract interface class BrowserHistory {
  /// The hash the page was opened with, such as `#/money`.
  String? get initialHash;

  /// Adds a history entry so Back returns to the page before this one.
  void push(String hash);

  /// Replaces the current entry, used when the address is normalised.
  void replace(String hash);

  /// Fires when the person presses Back or Forward, or edits the hash.
  Stream<String> get changes;
}

/// The browser's real history, or an in-memory one in tests.
BrowserHistory createBrowserHistory() => impl.createBrowserHistory();
