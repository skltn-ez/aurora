import 'dart:async';

import 'browser_history.dart';

BrowserHistory createBrowserHistory() => MemoryBrowserHistory();

/// A history that lives only in memory, for tests and non-web builds.
class MemoryBrowserHistory implements BrowserHistory {
  MemoryBrowserHistory({String? initialHash}) : _hash = initialHash;

  String? _hash;
  final List<String> pushed = <String>[];
  final StreamController<String> _changes =
      StreamController<String>.broadcast();

  @override
  String? get initialHash => _hash;

  @override
  void push(String hash) {
    pushed.add(hash);
    _hash = hash;
  }

  @override
  void replace(String hash) {
    _hash = hash;
  }

  @override
  Stream<String> get changes => _changes.stream;

  /// Simulates going Back or opening an address: updates the hash and fires
  /// exactly what the browser fires.
  void go(String hash) {
    _hash = hash;
    _changes.add(hash);
  }

  Future<void> close() => _changes.close();
}
