import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'browser_history.dart';

BrowserHistory createBrowserHistory() => WebBrowserHistory();

/// The real address bar. The page lives in `#/page` so reloads and the
/// browser's Back and Forward keep working without a server route.
class WebBrowserHistory implements BrowserHistory {
  WebBrowserHistory() {
    _onChange = (web.Event _) {
      if (!_changes.isClosed) _changes.add(_read());
    }.toJS;
    web.window.addEventListener('popstate', _onChange);
    web.window.addEventListener('hashchange', _onChange);
  }

  final StreamController<String> _changes =
      StreamController<String>.broadcast();
  late final JSFunction _onChange;

  String _read() => web.window.location.hash;

  @override
  String? get initialHash {
    final String hash = web.window.location.hash;
    return hash.isEmpty ? null : hash;
  }

  @override
  void push(String hash) {
    web.window.history.pushState(null, '', hash);
  }

  @override
  void replace(String hash) {
    web.window.history.replaceState(null, '', hash);
  }

  @override
  Stream<String> get changes => _changes.stream;
}
