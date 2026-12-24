/// Small things the online browser keeps between visits, behind a tiny
/// interface so tests can run without a browser.
library;

import 'web_storage_stub.dart'
    if (dart.library.js_interop) 'web_storage_web.dart'
    as impl;

abstract interface class WebSimplePrefs {
  /// True once the "Simple answers here" card was closed.
  bool get simpleHidden;

  /// Hides the card for good on this computer.
  void hideSimple();
}

WebSimplePrefs createSimplePrefs() => impl.createSimplePrefs();
