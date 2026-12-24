import 'package:web/web.dart' as web;

import 'web_storage.dart';

WebSimplePrefs createSimplePrefs() => _LocalSimplePrefs();

final class _LocalSimplePrefs implements WebSimplePrefs {
  static const String _key = 'aurora.simpleHidden';

  @override
  bool get simpleHidden {
    try {
      return web.window.localStorage.getItem(_key) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  void hideSimple() {
    try {
      web.window.localStorage.setItem(_key, '1');
    } catch (_) {}
  }
}
