import 'package:web/web.dart' as web;

import 'browser_store.dart';

BrowserStore createStore() => _WebStore();

final class _WebStore implements BrowserStore {
  static const String _key = 'aurora.pass';
  static const String _reloaded = 'aurora.reloaded';

  /// Used when the browser blocks storage; the pass then ends with the tab.
  String? _token;

  @override
  Uri get origin => Uri.parse(web.window.location.origin);

  @override
  Future<String?> readToken() async {
    try {
      return web.window.localStorage.getItem(_key) ?? _token;
    } catch (_) {
      return _token;
    }
  }

  @override
  Future<void> writeToken(String token) async {
    _token = token;
    try {
      web.window.localStorage.setItem(_key, token);
    } catch (_) {}
  }

  @override
  Future<void> clearToken() async {
    _token = null;
    try {
      web.window.localStorage.removeItem(_key);
    } catch (_) {}
  }

  @override
  void reloadOnce() {
    try {
      final web.Storage session = web.window.sessionStorage;
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int last = int.tryParse(session.getItem(_reloaded) ?? '') ?? 0;
      if (now - last < 60000) return;
      session.setItem(_reloaded, '$now');
    } catch (_) {
      return;
    }
    web.window.location.reload();
  }
}
